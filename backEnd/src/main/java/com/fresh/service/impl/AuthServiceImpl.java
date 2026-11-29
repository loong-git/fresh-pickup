package com.fresh.service.impl;

import com.baomidou.mybatisplus.core.conditions.query.LambdaQueryWrapper;
import com.baomidou.mybatisplus.core.conditions.update.LambdaUpdateWrapper;
import com.fresh.common.BizException;
import com.fresh.common.JwtUtil;
import com.fresh.common.PasswordUtil;
import com.fresh.common.R;
import com.fresh.entity.User;
import com.fresh.mapper.UserMapper;
import com.fresh.service.AuthService;
import com.fresh.service.InviteService;
import com.fresh.service.OrderService;
import lombok.extern.slf4j.Slf4j;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;

/**
 * 认证服务（T-M2-01）：
 * - send-code：验证码存内存（phone → code+过期时间），5 分钟有效，登录成功即作废（一次性）；
 *   TODO 云短信接入点：接入后删除 auth.dev-code 配置，改为短信服务商 SDK 发送随机码并落存储。
 * - login：验证码校验（不存在/过期/不匹配统一"验证码错误"，不给枚举探测信号）
 *   + 静默注册（phone UNIQUE，并发落库冲突回读）+ 签发 JWT + 认领存量订单。
 *   邀请新人（F-01.2）：新建账号分支在同一事务内完成 邀请码生成写回 + 绑定 invite_relation
 *   响应 data 加 isNew（向后兼容）；新人见面礼已改挂领券中心自行领取（F-05 券轨下线）。
 * - login-password / setPassword（T-M5）：PBKDF2 校验与落库（PasswordUtil），token 与 login 同源（JwtUtil）。
 */
@Slf4j
@Service
public class AuthServiceImpl implements AuthService {

    /** 验证码有效期 5 分钟（契约 M2-1） */
    private static final long CODE_TTL_MILLIS = 5 * 60 * 1000L;

    /** 内存验证码存储：key=手机号；量级为活跃登录手机号，登录成功/过期时清理，无需持久化 */
    private final Map<String, CodeEntry> codeStore = new ConcurrentHashMap<>();

    /** 同手机号发送时间戳（F-04.2 前置安全项自限）：60s 间隔 + 24h 滑动窗上限；内存计数重启清零 */
    private final Map<String, List<Long>> sendTimestamps = new ConcurrentHashMap<>();

    /** 同手机号发送间隔 60s（F-04.2 前置安全项） */
    private static final long SEND_INTERVAL_MILLIS = 60 * 1000L;

    /**
     * 同手机号 24h 滑动窗发送上限（F-04.2 起为 10，F-65 按用户决定放宽到 100）。
     * ⚠ 这条拦的是"对单一号码的骚扰与计费轰炸"，<b>不是防验证码爆破</b>——爆破由下面那道
     * {@code CODE_FAIL_LOCK_THRESHOLD} 拦。dev 下它是纯摩擦（无真实短信通道）；
     * prod 接真实短信后 100 条/日/号 = 攻击者可对任意号码刷 100 条计费短信，上线前需复核此值。
     */
    private static final int SEND_DAILY_LIMIT = 100;

    /** 每日上限滑动窗 24h */
    private static final long DAILY_WINDOW_MILLIS = 24 * 60 * 60 * 1000L;

    // ---------------------------------------------------------------
    // F-123 发码 429 机读原因（reason 为机读键，稳定不动；message 逐字不变）
    // ---------------------------------------------------------------

    /** 发码 429 data 里机读原因的键名 */
    static final String SMS_429_REASON_KEY = "reason";
    /** 60s 频控 reason：同号两次发送间隔不足 */
    static final String SMS_REASON_SEND_INTERVAL = "sms_send_interval";
    /** 日上限 reason：24h 滑动窗发送次数达 SEND_DAILY_LIMIT */
    static final String SMS_REASON_SEND_DAILY_LIMIT = "sms_send_daily_limit";
    /** 60s 频控的 retryAfterSeconds 真值（与 SEND_INTERVAL_MILLIS 同源同值） */
    private static final long SEND_INTERVAL_SECONDS = SEND_INTERVAL_MILLIS / 1000L;
    /** 日上限下 retryAfterSeconds 的兜底值：滑动窗内最早一次发送时间戳被并发清走算不出时回 1 小时 */
    private static final long DAILY_LIMIT_FALLBACK_SECONDS = 3600L;

    /**
     * 验证码失败锁（F-65）：同一手机号连续答错 5 次即锁 10 分钟并作废当前码。
     *
     * <p><b>补这一道是因为此前的闸门方向是反的</b>：{@code sendCode} 有 60s + 24h 两层自限，
     * 而 {@code login} 答错<b>既不计数也不作废</b>——码在 5 分钟 TTL 内可被无限次重试；
     * 端点上那枚 IP 维度 5 次/60s 换个代理就绕过，等于对爆破零防护。
     * 结果就是旧配置只拦得住正常用户（本项目自己的验收脚本就反复把号码烧到上限），拦不住攻击者。
     *
     * <p>阈值与时长刻意与 D-14 取货码核销那道锁同口径（5 次 / 10 分钟 / 429 带
     * {@code data.retryAfterSeconds}），不另立一套。
     */
    private static final int CODE_FAIL_LOCK_THRESHOLD = 5;

    /** 验证码失败锁锁定期 10 分钟 */
    private static final long CODE_FAIL_LOCK_TTL_MILLIS = 10 * 60 * 1000L;

    /** key=手机号；到期由下一次访问按 lockUntil 自然判定，不起清理任务（量级与 codeStore 同阶） */
    private final Map<String, CodeFail> codeFails = new ConcurrentHashMap<>();

    /** dev 固定验证码（auth.dev-code）；为空表示短信通道未接入（prod 配置为空串） */
    @Value("${auth.dev-code:}")
    private String devCode;

    @Autowired
    private UserMapper userMapper;
    @Autowired
    private OrderService orderService;
    @Autowired
    private InviteService inviteService;
    @Autowired
    private JwtUtil jwtUtil;

    @Override
    public void sendCode(String phone) {
        if (devCode == null || devCode.isBlank()) {
            // TODO 云短信：接入后此分支替换为真实发送，验证码改为随机 6 位
            throw new BizException("短信通道未接入，请联系管理员");
        }
        // F-04.2 前置安全项（同手机号自限，防配合固定验证码无限造号刷邀请冻结现金）：
        // 60s 内重复发送拒绝（429）；24h 滑动窗内超 SEND_DAILY_LIMIT 次拒绝（429）。
        // F-123：两支 429 经 data 带 reason 区分 60s 频控与日上限，前端据此换文案与倒计时秒数；
        // message 逐字不动（向后兼容：不读 data 的旧前端照旧）。
        long now = System.currentTimeMillis();
        // 锁定期内连发码也拒：否则被锁的人会以为"重发一张新码就能接着试"，那道锁等于没锁
        assertCodeNotLocked(phone, now);
        List<Long> stamps = sendTimestamps.computeIfAbsent(phone, k -> new ArrayList<>());
        synchronized (stamps) {
            stamps.removeIf(t -> now - t > DAILY_WINDOW_MILLIS);
            if (!stamps.isEmpty() && now - stamps.get(stamps.size() - 1) < SEND_INTERVAL_MILLIS) {
                throw new BizException(429, "发送太频繁，请 1 分钟后再试",
                        Map.of(SMS_429_REASON_KEY, SMS_REASON_SEND_INTERVAL, "retryAfterSeconds", SEND_INTERVAL_SECONDS));
            }
            if (stamps.size() >= SEND_DAILY_LIMIT) {
                throw new BizException(429, "今日发送次数已达上限，请明日再试",
                        Map.of(SMS_429_REASON_KEY, SMS_REASON_SEND_DAILY_LIMIT, "retryAfterSeconds", dailyLimitRetryAfterSeconds(stamps)));
            }
            stamps.add(now);
        }
        codeStore.put(phone, new CodeEntry(devCode, now + CODE_TTL_MILLIS));
        log.info("验证码已发送: phone={}（dev 固定验证码）", mask(phone));
    }

    @Override
    @Transactional // F-01.2/F-04：建号 + 邀请码写回 + 绑定 + 冻结邀请人现金同事务，任一失败整体回滚
    public Map<String, Object> login(String phone, String code, String inviteCode) {
        // —— 验证码校验：一次性，命中即作废；过期清理 ——
        long now = System.currentTimeMillis();
        assertCodeNotLocked(phone, now);
        CodeEntry entry = codeStore.get(phone);
        if (entry == null || entry.expireAt < now) {
            codeStore.remove(phone);
            // 无码/过期不计失败：那不构成一次有效猜测，计上只会误伤"想了一会儿才输"的正常人
            throw new BizException("验证码错误");
        }
        if (!entry.code.equals(code == null ? "" : code.trim())) {
            recordCodeFail(phone, now);
            throw new BizException("验证码错误");
        }
        codeStore.remove(phone);
        codeFails.remove(phone);

        // —— 静默注册：user.phone UNIQUE，并发首登唯一约束冲突后回读 ——
        boolean isNew = false;
        User user = userMapper.selectOne(new LambdaQueryWrapper<User>().eq(User::getPhone, phone));
        if (user == null) {
            user = new User();
            user.setPhone(phone);
            try {
                userMapper.insert(user);
                isNew = true;
            } catch (DuplicateKeyException e) {
                user = userMapper.selectOne(new LambdaQueryWrapper<User>().eq(User::getPhone, phone));
            }
        }

        // F-122：封禁判定在验码之后（未持码者探测不到该号状态）、邀请绑定/认领/签发 token 之前
        if (user != null && User.STATUS_BANNED.equals(user.getStatus())) {
            throw new BizException(R.CODE_FORBIDDEN, "账号已被封禁");
        }

        if (isNew) {
            // —— 邀请新人（F-01.2 新用户分支，同一事务内）：① 邀请码生成查重写回（存量用户
            //    由 GET /api/invite/me 惰性生成，此处失败不影响登录，惰性链路兜底）；
            //    ② inviteCode 有效（能查到邀请人且≠自己）→ insert invite_relation + 冻结邀请人现金；
            //    无效/重复绑定静默忽略（见 InviteServiceImpl#bindOnRegister）
            inviteService.ensureInviteCode(user);
            inviteService.bindOnRegister(user, inviteCode);
        }
        // 老用户（含并发冲突回读）带邀请码一律忽略（F-01.0 裁定），isNew=false

        // —— 认领存量订单（契约 M2-4）：登录成功把该手机号历史订单归属到本用户 ——
        int claimed = orderService.claimOrdersByPhone(phone, user.getId());
        if (claimed > 0) {
            log.info("登录认领存量订单: phone={}, claimed={}", mask(phone), claimed);
        }

        String token = jwtUtil.createToken(user.getId());
        // R8：登录响应 user 透传 avatar（NULL=未设置，前端兜默认 SVG 头像）；
        // Map.of 不允许 null 值，avatar 可空故用 LinkedHashMap
        Map<String, Object> userVo = new java.util.LinkedHashMap<>();
        userVo.put("id", user.getId());
        userVo.put("phone", user.getPhone());
        userVo.put("avatar", user.getAvatar());
        return Map.of(
                "token", token,
                "user", userVo,
                "hasPassword", hasPassword(user),
                "isNew", isNew);
    }

    @Override
    public Map<String, Object> loginPassword(String phone, String password) {
        // S2（轮19）：密码路径补按手机号失败锁——此前只有端点 IP 桶（AuthController:53），换 IP 可对
        // 固定手机号持续爆破。复用 F-65 验证码失败锁同一把锁：同 codeFails map、同
        // CODE_FAIL_LOCK_THRESHOLD/CODE_FAIL_LOCK_TTL_MILLIS 常量、同 429 信封形状，5 次/10 分钟口径
        // 与验证码路径逐字一致。锁住的是「这个手机号的登录」而非某一张码，故：
        // ① 锁定窗口内连正确口令也拒（照验证码锁「锁优先于比对」语义）；
        // ② 验证码路径答错烧掉的计数同样计入密码路径（合并计数，防两路径交替摊薄单路径阈值），
        //    反之密码爆破 5 次也会锁住验证码登录——同一把锁管手机号的全部登录通道。
        // 不加新组件不引入 Redis：内存态单实例有效是全仓已登记债务，本批不扩大。
        long now = System.currentTimeMillis();
        assertPasswordNotLocked(phone, now);
        User user = userMapper.selectOne(new LambdaQueryWrapper<User>().eq(User::getPhone, phone));
        // 未注册与未设置密码统一引导验证码登录：不给"手机号是否注册"的枚举探测信号（与 login 验证码话术同思路）
        if (user == null || !hasPassword(user)) {
            throw new BizException("该手机号尚未设置密码，请先使用验证码登录");
        }
        if (!PasswordUtil.verify(password == null ? "" : password, user.getPasswordHash())) {
            recordPasswordFail(phone, now);
            throw new BizException("手机号或密码错误");
        }
        // 验密成功清失败计数（与 login 验码成功后 codeFails.remove 同口径）：本人已证明，不背旧账
        codeFails.remove(phone);
        // F-122：判封禁必须在密码校验之后——否则会给未持密码者一个手机号状态探测信号
        if (User.STATUS_BANNED.equals(user.getStatus())) {
            throw new BizException(R.CODE_FORBIDDEN, "账号已被封禁");
        }
        String token = jwtUtil.createToken(user.getId());
        // R8：同 login，user 透传 avatar（可空用 LinkedHashMap）
        Map<String, Object> userVo = new java.util.LinkedHashMap<>();
        userVo.put("id", user.getId());
        userVo.put("phone", user.getPhone());
        userVo.put("avatar", user.getAvatar());
        return Map.of(
                "token", token,
                "user", userVo,
                "hasPassword", true);
    }

    @Override
    public void setPassword(Long userId, String password) {
        int updated = userMapper.update(null, new LambdaUpdateWrapper<User>()
                .eq(User::getId, userId)
                .set(User::getPasswordHash, PasswordUtil.encode(password)));
        if (updated <= 0) {
            // userId 来自已验证 token，正常必命中；兜底防静默失败
            throw new BizException("用户不存在，请重新登录");
        }
        log.info("密码已设置: userId={}", userId);
    }

    /** hasPassword 口径：password_hash 非空非空白（迁移前的存量用户该列为 NULL） */
    private boolean hasPassword(User user) {
        return user.getPasswordHash() != null && !user.getPasswordHash().isBlank();
    }

    @Override
    @Transactional // F-08：旧码/新码校验 + 换绑 UPDATE 同一事务，UPDATE 失败整体回滚不留半态
    public String changePhone(Long userId, String oldPhoneCode, String newPhone, String newPhoneCode) {
        // ① 从 token 的 userId 反查当前用户，旧手机号以库里为准（不信任前端传旧号）
        User user = userMapper.selectById(userId);
        if (user == null) {
            throw new BizException("用户不存在，请重新登录");
        }

        // ② 当前手机号验证码：与 login 同口径（不存在/过期/不匹配统一"验证码错误"，命中即作废）
        consumeCode(user.getPhone(), oldPhoneCode);

        // ③ 新号格式（DTO @Pattern 已在入口拦一道，此处兜底防绕过入口直调 service）
        if (newPhone == null || !newPhone.matches("1[3-9]\\d{9}")) {
            throw new BizException("请输入正确的手机号");
        }

        // ④ 新号验证码：send-code 发到新号的码，同样一次性命中作废
        consumeCode(newPhone, newPhoneCode);

        // ⑤ 新号未注册：user.phone UNIQUE，已有归属即拒绝（含新号=当前号的自杀式请求）
        User occupant = userMapper.selectOne(new LambdaQueryWrapper<User>().eq(User::getPhone, newPhone));
        if (occupant != null) {
            throw new BizException("该手机号已注册");
        }

        // ⑥ 换绑：密码/头像/订单/优惠券/邀请关系随 user 行保留（userId 不变）；
        //    ⑤→⑥ 并发窗口（他方此刻抢注新号）由 uk_phone 唯一键兜底，冲突转业务 400
        try {
            int updated = userMapper.update(null, new LambdaUpdateWrapper<User>()
                    .eq(User::getId, userId)
                    .set(User::getPhone, newPhone));
            if (updated <= 0) {
                throw new BizException("用户不存在，请重新登录");
            }
        } catch (DuplicateKeyException e) {
            throw new BizException("该手机号已注册");
        }
        log.info("更换手机号成功: userId={}, {} -> {}", userId, mask(user.getPhone()), mask(newPhone));
        return newPhone;
    }

    /**
     * 验证码一次性消费（F-08，与 login 校验逻辑同口径）：codeStore 命中即作废 remove；
     * 不存在/过期/不匹配统一"验证码错误"，不给枚举探测信号。
     */
    private void consumeCode(String phone, String code) {
        CodeEntry entry = codeStore.get(phone);
        if (entry == null || entry.expireAt < System.currentTimeMillis()) {
            codeStore.remove(phone);
            throw new BizException("验证码错误");
        }
        if (!entry.code.equals(code == null ? "" : code.trim())) {
            throw new BizException("验证码错误");
        }
        codeStore.remove(phone);
    }

    /**
     * 日上限 429 的 {@code retryAfterSeconds} 现算（F-123）：按滑动窗内最早一次发送时间
     * + 1s 起算到 24h 窗放行（粗算口径，契约 §2 允许）。窗口清理后列表不会为空——调用点
     * 恰是 {@code stamps.size() >= SEND_DAILY_LIMIT} 分支；理论竞态（读与算之间被并发清空）
     * 或值算不出时回兜底 3600，宁可多报也不虚报提前可试。
     * 持有方已同步 {@code stamps}，本方法不做二次同步。
     */
    private static long dailyLimitRetryAfterSeconds(List<Long> stamps) {
        if (stamps == null || stamps.isEmpty()) {
            return DAILY_LIMIT_FALLBACK_SECONDS;
        }
        long earliest = stamps.stream().min(Long::compare).orElse(Long.MAX_VALUE);
        long seconds = (earliest + DAILY_WINDOW_MILLIS + 1000L - System.currentTimeMillis()) / 1000L;
        return seconds > 0 ? seconds : DAILY_LIMIT_FALLBACK_SECONDS;
    }

    /** 日志脱敏 138****1234 */
    private String mask(String phone) {
        return phone.substring(0, 3) + "****" + phone.substring(7);
    }

    /**
     * 验证码失败锁检查（F-65）。必须在比对任何码之前调用。
     * 剩余时长取真实差值向上取整经 {@code data.retryAfterSeconds} 下发，不在文案里写死秒数
     * （与 D-14 取货码那道锁同一口径）。
     */
    private void assertCodeNotLocked(String phone, long now) {
        CodeFail fail = codeFails.get(phone);
        if (fail == null || fail.lockUntil() <= now) {
            return;
        }
        long retryAfterSeconds = (fail.lockUntil() - now + 999) / 1000;
        log.warn("验证码失败锁定期内被拒: phone={}, 剩余={}s", mask(phone), retryAfterSeconds);
        throw new BizException(R.CODE_TOO_MANY_REQUESTS, R.MSG_TOO_MANY_REQUESTS,
                Map.of("retryAfterSeconds", retryAfterSeconds));
    }

    /**
     * 答错记账（F-65）。到阈值才上锁，所以正常人手滑一两次不受任何影响；
     * 上锁的同时作废当前码，否则攻击者拿到锁定期结束还能拿同一张码接着试。
     * 计数走 {@code compute} 保证并发下不丢计数（多实例部署时它是内存态、各自独立，
     * 与 codeStore/sendTimestamps 同一已知边界，见类注释）。
     */
    private void recordCodeFail(String phone, long now) {
        CodeFail after = codeFails.compute(phone, (k, cur) -> {
            int count = (cur == null ? 0 : cur.count()) + 1;
            // 上锁即把计数归零：出锁后重新给 5 次机会，而不是接着上一次的数往下走
            return count >= CODE_FAIL_LOCK_THRESHOLD
                    ? new CodeFail(0, now + CODE_FAIL_LOCK_TTL_MILLIS)
                    : new CodeFail(count, 0L);
        });
        if (after.lockUntil() > 0L) {
            codeStore.remove(phone);
            log.warn("验证码连续答错 {} 次：锁定该手机号登录与发码 {} 分钟并作废当前码: phone={}",
                    CODE_FAIL_LOCK_THRESHOLD, CODE_FAIL_LOCK_TTL_MILLIS / 60000, mask(phone));
        }
    }

    /** 验证码条目：code + 过期时间戳 */
    private record CodeEntry(String code, long expireAt) {
    }

    /** 验证码失败记录（F-65）：窗口内已答错次数 + 锁到期时间戳（0=未锁） */
    private record CodeFail(int count, long lockUntil) {
    }

    // ---------------------------------------------------------------
    // S2（轮19）：密码登录按手机号失败锁——复用验证码失败锁（F-65）同一把锁
    // ---------------------------------------------------------------

    /**
     * 密码登录失败锁检查（S2）。与 {@link #assertCodeNotLocked} 共用 {@link #codeFails} 同一把锁
     * （同 map/同 {@code CODE_FAIL_LOCK_THRESHOLD}/{@code CODE_FAIL_LOCK_TTL_MILLIS}/同 429 信封形状），
     * 口径与验证码路径逐字一致（5 次/10 分钟；剩余时长真实差值向上取整经
     * {@code data.retryAfterSeconds} 下发）。锁定窗口内连正确口令也拒——照验证码锁
     * 「锁优先于比对」语义。必须在一任何比对（含「未设置密码」引导句）之前调用，
     * 与 {@code assertCodeNotLocked} 的调用纪律同款。独立成方法只为让锁定日志与验证码路径
     * 区分来源（审计排查时不被「验证码」字样误导），锁本体是同一份内存态。
     */
    private void assertPasswordNotLocked(String phone, long now) {
        CodeFail fail = codeFails.get(phone);
        if (fail == null || fail.lockUntil() <= now) {
            return;
        }
        long retryAfterSeconds = (fail.lockUntil() - now + 999) / 1000;
        log.warn("密码登录失败锁定期内被拒: phone={}, 剩余={}s", mask(phone), retryAfterSeconds);
        throw new BizException(R.CODE_TOO_MANY_REQUESTS, R.MSG_TOO_MANY_REQUESTS,
                Map.of("retryAfterSeconds", retryAfterSeconds));
    }

    /**
     * 密码答错记账（S2）。与 {@link #recordCodeFail} 同 map 同口径：{@code compute} 原子计数不丢、
     * 满 {@code CODE_FAIL_LOCK_THRESHOLD} 即上锁、上锁同时计数归零（出锁重新给满 5 次）。
     * 密码路径没有「当前码」可作废，但上锁同时清 {@code codeStore}——与验证码锁语义对称
     * （锁的是手机号登录，验证码通道一并歇了），封死「锁密码、验证码照进」的旁路。
     */
    private void recordPasswordFail(String phone, long now) {
        CodeFail after = codeFails.compute(phone, (k, cur) -> {
            int count = (cur == null ? 0 : cur.count()) + 1;
            return count >= CODE_FAIL_LOCK_THRESHOLD
                    ? new CodeFail(0, now + CODE_FAIL_LOCK_TTL_MILLIS)
                    : new CodeFail(count, 0L);
        });
        if (after.lockUntil() > 0L) {
            codeStore.remove(phone);
            log.warn("密码连续答错 {} 次：锁定该手机号登录与发码 {} 分钟: phone={}",
                    CODE_FAIL_LOCK_THRESHOLD, CODE_FAIL_LOCK_TTL_MILLIS / 60000, mask(phone));
        }
    }
}

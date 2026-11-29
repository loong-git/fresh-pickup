package com.fresh.service.impl;

import com.fresh.common.BizException;
import com.fresh.common.JwtUtil;
import com.fresh.common.PasswordUtil;
import com.fresh.common.R;
import com.fresh.entity.User;
import com.fresh.mapper.UserMapper;
import com.fresh.service.InviteService;
import com.fresh.service.OrderService;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

import java.lang.reflect.Field;
import java.util.Map;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyLong;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

/**
 * S2（轮19）密码登录按手机号失败锁契约单测（照 {@code AuthBanCheckTest} 装配姿势：直接 new +
 * 反射注入，不起容器不落库）。S2 病根：loginPassword 此前只有端点 IP 桶，换 IP 可对固定手机号
 * 持续爆破——修复为复用 F-65 验证码失败锁同一把锁（同 codeFails map/同常量/同 429 信封，
 * 5 次/10 分钟口径逐字一致）。
 *
 * <p><b>要证明的四件事</b>：
 * ① 密码答错 1~4 次不锁（正常人手滑不受影响），第 5 次答对仍能登录且计数清零；
 * ② 答错满 5 次即锁，且<b>锁优先于口令比对</b>：锁定期内连<b>正确口令</b>也被 429 拒
 *    （照验证码锁语义——锁住的是手机号登录，不是某一次猜测）；
 * ③ 429 的 {@code data.retryAfterSeconds} 是真实剩余秒数（>0 且 ≤10 分钟），不是写死文案；
 * ④ 与验证码路径同一把锁的互见性：验证码路径烧掉的失败计数同样计入密码路径（合并计数，
 *    防两路径交替摊薄单路径阈值）——钉住共享 codeFails 这一实现语义。
 *
 * <p><b>本类测不成什么</b>：锁的 10 分钟到期恢复不在证明力之内（单测不睡 10 分钟），
 * 形状由 ② 的反向（未满阈值放行）夹住；多实例内存态各自独立的既有边界与 codeStore 相同，
 * 不在本类重复断言。
 */
class AuthPasswordFailLockTest {

    private static final String PHONE = "13800001234";
    private static final String PASSWORD = "s2-Passw0rd";
    private static final Long USER_ID = 7L;
    private static final String TOKEN = "test-token";
    private static final int THRESHOLD = 5;

    private UserMapper userMapper;
    private JwtUtil jwtUtil;
    private AuthServiceImpl service;

    @BeforeEach
    void setUp() throws Exception {
        userMapper = mock(UserMapper.class);
        jwtUtil = mock(JwtUtil.class);
        when(jwtUtil.createToken(anyLong())).thenReturn(TOKEN);

        service = new AuthServiceImpl();
        inject(service, "userMapper", userMapper);
        inject(service, "orderService", mock(OrderService.class));
        inject(service, "inviteService", mock(InviteService.class));
        inject(service, "jwtUtil", jwtUtil);
        inject(service, "devCode", "123456");
    }

    private static void inject(Object target, String name, Object value) throws Exception {
        Field f = target.getClass().getDeclaredField(name);
        f.setAccessible(true);
        f.set(target, value);
    }

    /** 有密码的 active 用户行 */
    private static User passwordUser() {
        User u = new User();
        u.setId(USER_ID);
        u.setPhone(PHONE);
        u.setStatus(User.STATUS_ACTIVE);
        u.setPasswordHash(PasswordUtil.encode(PASSWORD));
        return u;
    }

    @SuppressWarnings("unchecked")
    private static Map<String, ?> failRecords(AuthServiceImpl svc) throws Exception {
        Field f = AuthServiceImpl.class.getDeclaredField("codeFails");
        f.setAccessible(true);
        return (Map<String, ?>) f.get(svc);
    }

    /** ① 前四次答错不锁，第五次答对能过且计数清零 */
    @Test
    void 密码答错四次不锁且第五次答对仍能登录并清计数() throws Exception {
        when(userMapper.selectOne(any())).thenReturn(passwordUser());

        for (int i = 1; i < THRESHOLD; i++) {
            BizException e = assertThrows(BizException.class, () -> service.loginPassword(PHONE, "wrong"));
            assertEquals(R.CODE_BAD_REQUEST, e.getCode(), "第 " + i + " 次答错应仍是 400「手机号或密码错误」而非上锁");
            assertEquals("手机号或密码错误", e.getMessage());
        }
        assertTrue(failRecords(service).containsKey(PHONE), "答错四次应已留下失败记录，否则这条断言是空的");

        // 第五次给正确口令：放行（阈值语义=第 5 次「答错」才上锁）
        Map<String, Object> out = service.loginPassword(PHONE, PASSWORD);
        assertEquals(TOKEN, out.get("token"));
        // 成功验密清失败计数（与 login 验码成功后 codeFails.remove 同口径）：不背旧账
        assertTrue(failRecords(service).isEmpty(), "成功登录必须清掉失败计数，否则跨会话累加会把正常用户锁死");
    }

    /** ② 答错满 5 次即锁，锁定期内连正确口令也 429 拒（锁优先于口令比对） */
    @Test
    void 密码答错满五次即锁且锁内正确口令也拒() {
        when(userMapper.selectOne(any())).thenReturn(passwordUser());

        for (int i = 0; i < THRESHOLD; i++) {
            assertThrows(BizException.class, () -> service.loginPassword(PHONE, "wrong"));
        }
        BizException e = assertThrows(BizException.class, () -> service.loginPassword(PHONE, PASSWORD));
        assertEquals(R.CODE_TOO_MANY_REQUESTS, e.getCode(),
                "锁定期内即使拿正确口令也被 429 拒（锁优先于比对，照验证码锁语义）");
    }

    /** ③ 锁的 429 带真实剩余秒数（data.retryAfterSeconds ∈ (0, 600]） */
    @Test
    void 密码锁的429带真实剩余秒数() {
        when(userMapper.selectOne(any())).thenReturn(passwordUser());

        for (int i = 0; i < THRESHOLD; i++) {
            assertThrows(BizException.class, () -> service.loginPassword(PHONE, "wrong"));
        }
        BizException e = assertThrows(BizException.class, () -> service.loginPassword(PHONE, PASSWORD));
        Object data = e.getData();
        assertTrue(data instanceof Map, "429 要经 data 带结构化载荷（与 F-65 验证码锁同形状）");
        Object seconds = ((Map<?, ?>) data).get("retryAfterSeconds");
        assertNotNull(seconds);
        long n = ((Number) seconds).longValue();
        assertTrue(n >= 1 && n <= 600, "retryAfterSeconds 应落在 (0, 600] 内，实际=" + n);
    }

    /** ④ 与验证码路径同一把锁的互见性：验证码路径烧掉的计数计入密码路径（共享 codeFails 合并计数） */
    @Test
    void 验证码路径的失败计数同样计入密码路径() throws Exception {
        when(userMapper.selectOne(any())).thenReturn(passwordUser());

        // 验证码路径答错 4 次：先发一张码（无码不计失败是 F-65 既有语义），再连打 4 次错码——
        // 前 4 次答错不作废码（F-65 ①），一张码足够
        service.sendCode(PHONE);
        for (int i = 0; i < THRESHOLD - 1; i++) {
            assertThrows(BizException.class, () -> service.login(PHONE, "000000", null));
        }
        // 密码路径再答错 1 次：合计满 5 → 上锁（两路径交替摊薄单路径阈值的爆破面被封死）
        assertThrows(BizException.class, () -> service.loginPassword(PHONE, "wrong"));
        BizException e = assertThrows(BizException.class, () -> service.loginPassword(PHONE, PASSWORD));
        assertEquals(R.CODE_TOO_MANY_REQUESTS, e.getCode(),
                "验证码 4 次 + 密码 1 次合并计数满 5 即锁（同一把 codeFails 锁）");
        // 发码同锁互见（recordPasswordFail 上锁即锁发码，与验证码锁同语义）
        BizException sendEx = assertThrows(BizException.class, () -> service.sendCode(PHONE));
        assertEquals(R.CODE_TOO_MANY_REQUESTS, sendEx.getCode(), "密码路径上锁后发码同样被拒（锁住的是手机号登录）");
    }
}

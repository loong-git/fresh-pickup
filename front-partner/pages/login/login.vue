<template>
  <view class="login-page">
    <!-- ==================== 1. 品牌门厅（P11-48 §1-①） ==================== -->
    <view class="hero">
      <view class="hero-top">
        <!-- 品牌行（P11-48 §1-①）：原 emoji 图标换成「鲜」字玻璃方块 -->
        <view class="hero-brand">
          <view class="hero-mark"><text class="hero-mark-text">鲜</text></view>
          <text class="hero-name">生鲜主理人端</text>
          <text class="hero-fresh">·鲜</text>
          <text class="hero-pill">主理人端</text>
        </view>
        <!-- P11-48 §1-③：H5 主题切换钮（整段仅 H5 渲染；图标纯 CSS 绘制，不内联 SVG） -->
        <!-- #ifdef H5 -->
        <view class="theme-btn" :aria-label="theme === 'dark' ? '切换到浅色' : '切换到深色'" @click="toggleTheme">
          <view v-if="theme === 'light'" class="theme-moon"></view>
          <view v-else class="theme-sun">
            <view class="theme-sun-core"></view>
            <view class="theme-sun-ray theme-sun-ray-0"></view>
            <view class="theme-sun-ray theme-sun-ray-1"></view>
            <view class="theme-sun-ray theme-sun-ray-2"></view>
            <view class="theme-sun-ray theme-sun-ray-3"></view>
          </view>
        </view>
        <!-- #endif -->
      </view>

      <!-- 主文案（P11-48 §1-①）：眉标「主理人工作台」+ 两行标题 -->
      <view class="hero-copy">
        <view class="hero-eyebrow">
          <view class="hero-eyebrow-bar"></view>
          <text class="hero-eyebrow-text">主理人工作台</text>
        </view>
        <view class="hero-title">
          <text class="hero-title-line">到货、核销、结算，</text>
          <text class="hero-title-line">一个工作台照看。</text>
        </view>
      </view>

      <!-- 线稿插画「配送路线」：纯 CSS 装饰，不拦截点击（P11-48 §1-①） -->
      <view class="hero-art">
        <view class="hero-ring hero-ring-1"></view>
        <view class="hero-ring hero-ring-2"></view>
        <view class="hero-ring hero-ring-3"></view>
        <view class="hero-ring hero-ring-4"></view>
        <view class="hero-route"><view class="hero-dot"></view></view>
        <view class="hero-store"></view>
        <view class="hero-end"></view>
      </view>
    </view>

    <!-- ==================== 2. 表单区（P11-48 §1-②） ==================== -->
    <view class="sheet">
      <!-- ==================== 2. 登录态静默复查中（storage 有 partner_token 时先确认还能不能用，
               避免已绑店主理人每次冷启都要重新收一次验证码） ==================== -->
      <view v-if="checking" class="card checking-card">
        <text class="checking-text">正在校验登录状态…</text>
      </view>

      <!-- ==================== 3. 「访问受限」引导态（stores 回 403；D1 口径）
               403 只说明「这个账号此刻进不了工作台」，前端不断言具体原因：归属集合为空、账号未开通、
               门店已停业、账号被限制（F-122 封禁也回同一枚 403——AuthInterceptor 只回 MSG_FORBIDDEN，
               只有登录接口才开始区分封禁）都落这一态，故文案只列举可能，把判定交回用户与平台。
               主理人身份不占 user.role，而是 store.owner_user_id 的归属集合（AuthInterceptor.java 的 ATTR_PARTNER_STORE_IDS）。
               F-123 起信封 data.reason 带机读原因（no_store / user_banned），命中白名单时说明行换成认句（forbiddenReasonText），
               取不到维持列举式逐字。
               账号本身是登录成功的，故不清登录态、不跳工作台，给两条明确去向：
               ①「去申请入驻」（pages/apply/apply 已在 pages.json 注册，真 navigateTo 过去）
               ②「重新检查」（平台刚给这个账号绑店/恢复状态后自救，不用重收验证码）——它带 429 秒级冷却 ==================== -->
      <view v-else-if="forbidden" class="card guide-card">
        <text class="guide-title">访问受限</text>
        <!-- F-123：说明行按 data.reason 分支——命中认句时整句换成认句（showForbidden 判好的 forbiddenReasonText，
             主语即认句自带的「该账号」，不再拼「当前账号{{phone}}」前缀以免主语重复），并保留原句尾缀；
             未命中时维持 D1 列举式整句逐字（含号码行内 v-if 的原形状）；两支互斥不同现 -->
        <text v-if="forbiddenReasonText" class="guide-text">{{ forbiddenReasonText }}，请核对账号状态或联系平台</text>
        <text v-else class="guide-text">
          当前账号<text v-if="forbiddenPhone" class="guide-strong"> {{ forbiddenPhone }} </text>可能没有门店归属或账号受限（未开通 / 已停业 / 被限制），请核对账号状态或联系平台
        </text>
        <!-- 老状态 storage 无 partner_login_phone 时 forbiddenPhone 为空：这一行不能出现「该手机号」空指代，故按有无号码分两个表述 -->
        <text v-if="forbiddenPhone" class="guide-text">可以先提交入驻申请，也可以让平台把已有自提点绑定到该手机号，之后重新检查即可进入工作台</text>
        <text v-else class="guide-text">可以先提交入驻申请，也可以让平台把已有自提点绑定到该账号，之后重新检查即可进入工作台</text>
        <!-- 后端 403 的 message 原样透出一行（前端不改写、不猜原因），排查时能一眼看出是拦截器还是别的来源 -->
        <text v-if="forbiddenMessage" class="guide-tip">{{ forbiddenMessage }}</text>
        <button class="btn-main" @click="goStoreApply"><text>去申请入驻</text></button>
        <!-- 重试入口的唯一冷却处：一次「重新检查」就打一次 GET /api/partner/stores（USER 30 次/分），
             连点只会续限流桶，故 429 后给秒级冷却（原商家端商品列表页，2026-12-25 P12-2 已下线，其 retryPillText 冷却态模板） -->
        <text v-if="!retryLock" class="guide-link" @click="restoreSession">我已开通，重新检查</text>
        <text v-else class="guide-link guide-link-cooling">{{ retryLock }}s后可重新检查</text>
        <text class="guide-link guide-link-plain" @click="switchAccount">换个账号</text>
      </view>

      <!-- ==================== 4. 登录表单（验证码 / 密码双通道） ==================== -->
      <template v-else>
        <!-- 分段页签（P11-48 §1-② 替代下划线页签） -->
        <view class="seg">
          <view class="seg-item" :class="{ 'seg-item-active': activeTab === 'sms' }" @click="switchTab('sms')">
            <text class="seg-text" :class="{ 'seg-text-active': activeTab === 'sms' }">验证码登录</text>
          </view>
          <view class="seg-item" :class="{ 'seg-item-active': activeTab === 'password' }" @click="switchTab('password')">
            <text class="seg-text" :class="{ 'seg-text-active': activeTab === 'password' }">密码登录</text>
          </view>
        </view>

        <!-- 4.1 验证码登录 -->
        <view class="login-form" v-if="activeTab === 'sms'">
          <view class="field-group">
            <text class="field-label">手机号</text>
            <view class="field">
              <input
                class="field-input"
                v-model="smsPhone"
                type="number"
                maxlength="11"
                placeholder="请输入手机号码"
                placeholder-style="color:var(--c-text-3);"
              />
            </view>
          </view>
          <view class="field-group">
            <text class="field-label">验证码</text>
            <view class="field-row">
              <view class="field field-flex">
                <input
                  class="field-input"
                  v-model="smsCode"
                  type="number"
                  maxlength="6"
                  placeholder="请输入验证码"
                  placeholder-style="color:var(--c-text-3);"
                />
              </view>
              <button
                class="btn-send"
                :class="{ 'btn-send-disabled': codeSending || smsCountdown > 0 }"
                :disabled="codeSending || smsCountdown > 0"
                @click="sendSmsCode"
              ><text>{{ codeSending ? '发送中…' : (smsCountdown > 0 ? smsResendPillText : '获取验证码') }}</text></button>
            </view>
          </view>
          <text class="dev-hint" v-if="devHint">开发环境验证码固定为 123456</text>
          <button class="btn-main login-submit" :class="{ 'btn-disabled': smsLogging || loginLock > 0 }" :disabled="smsLogging || loginLock > 0" @click="loginBySms"><text>{{ smsLogging ? '登录中…' : (loginLock > 0 ? loginLockPillText : '登录') }}</text></button>
          <text class="form-hint form-hint-loose">未注册手机号验证通过后将自动注册（注册后可直接提交入驻申请；已由平台绑定自提点的账号才能进工作台）</text>
        </view>

        <!-- 4.2 密码登录 -->
        <view class="login-form" v-else>
          <view class="field-group">
            <text class="field-label">手机号</text>
            <view class="field">
              <input
                class="field-input"
                v-model="pwdPhone"
                type="number"
                maxlength="11"
                placeholder="请输入手机号码"
                placeholder-style="color:var(--c-text-3);"
              />
            </view>
          </view>
          <view class="field-group">
            <text class="field-label">密码</text>
            <view class="field">
              <input
                class="field-input"
                v-model="pwdPassword"
                :password="true"
                maxlength="20"
                placeholder="请输入密码（6-20位）"
                placeholder-style="color:var(--c-text-3);"
              />
            </view>
          </view>
          <button class="btn-main login-submit" :class="{ 'btn-disabled': pwdLogging || loginLock > 0 }" :disabled="pwdLogging || loginLock > 0" @click="loginWithPassword"><text>{{ pwdLogging ? '登录中…' : (loginLock > 0 ? loginLockPillText : '登录') }}</text></button>
          <text class="form-hint form-hint-loose">未设置过密码的账号请用验证码登录</text>
        </view>
      </template>
    </view>
  </view>
</template>

<script>
// 主理人端登录页（F-18.15 §4）：拷自原商家端登录页（2026-12-25 P12-2 已下线）并只改「身份判定」这一处实质差异。
// 与商家端的差异清单（其余表单手感/倒计时/错误文案分流一律照母版）：
// ① 母版调 getMerchantMe()（两处调用），本页调 getPartnerStores()，且两处收敛进同一个
//    resolveIdentity()（§4 明令「判定函数与文案分流写在同一个 resolveIdentity() 里，别散到 onLoad/onLogin 两处」）；
// ② 403 的含义不同：商家端 403 = 角色不是 merchant 或账号被限制（F-122 封禁同回 403，只能等平台代开通）；
//    主理人端 403 = token 有效但进不了工作台——store.owner_user_id 归属集合为空（AuthInterceptor 的 /api/partner/ 分支）
//    与账号本身受限（未开通 / 已停业 / 被限制）回的是同一枚 MSG_FORBIDDEN，故文案只列举可能、不断言原因（D1）；
//    其中「无门店归属」这一支是用户自己能走通的路——所以引导态给「去申请入驻」主按钮，而不是只有一句「等平台开通」；
// ③ 429 多了 retryLock 冷却（「重新检查」是反复打 /api/partner/stores 的入口，USER 30 次/分）。
// C 端专属逻辑一律不引进来：邀请码横幅与 inviteCode 透传、头像入 store、设置密码卡区、syncPickupFromServer
// 之类的 C 端启动链（主理人端无「默认自提点」概念，C-7 明令）。
// redirect 回跳：母版本身就没实现（原商家端登录页，2026-12-25 P12-2 已下线，已注明「登录成功的唯一去处仍是 reLaunch 工作台」），
// 本页保持同款——契约 §4 把 redirect 列为「照母版」的一项，母版没有即不补，见本轮回报的契约疑点。
import { sendCode, login, loginPassword, getPartnerStores, retrySecondsOf, coolingText, cooldownPillText, resendPillText } from '@/api/index.js'
import '@/styles/common.css'

// 登录成功后的唯一去处（工作台）与入驻申请页路由。
// pages/apply/apply 已由 F-18.19 交付并在 pages.json 注册（apply 那条），所以这里是真 navigateTo，
// 跳过去就是申请表单页；写法与 workspace.vue 的同名方法 goStoreApply() 一致。
const WORKSPACE_PAGE = '/pages/workspace/workspace'
const APPLY_PAGE = '/pages/apply/apply'

// 本页路由（滚轮栈顶守卫用，须与 pages.json 的 path 逐字一致）——P11-19 照 verify 模式补齐（轮4 审计 P-4）
const PAGE_ROUTE = 'pages/login/login'

// F-23/FP-3：429 冷却时长不再硬编码 60——后端 429 信封的 data.retryAfterSeconds 优先，取不到才回落本地 60。
// 回落值口径：它是本页所撞限流档（USER 维度 @RateLimit）的整窗长度，是「后端不给 data 时的保守上限」，
// 不是回速（回速远小于窗口），两个数不是一回事，别混成一个值。
const RETRY_FALLBACK_SECONDS = 60

// retrySecondsOf 已收敛到 api 层（F-25 路 1）：front-partner 内唯一实现是 front-partner/api/index.js 的 retrySecondsOf，
// 页内私有副本已删；本页档位由上面的 RETRY_FALLBACK_SECONDS 作为第二参传进去。
// 载荷来源：请求层 handleEnvelope 的 reject 带 data（front-partner/api/index.js 的 handleEnvelope 早已透传），
// 网络异常/信封不可解析时 data 为 null，走上面的本地回落。

export default {
  data() {
    return {
      activeTab: 'sms', // 当前 tab：'sms' 验证码登录 | 'password' 密码登录
      // 验证码登录表单
      smsPhone: '',
      smsCode: '',
      codeSending: false,
      smsCountdown: 0,
      smsTimer: null,
      // 启动本轮倒计时的手机号：后端发码限流按号码维度（AuthServiceImpl 的 sendCode 限流段，具名后不挂行号），
      // 输入框换号时据此判定是否该收掉上一个号码的冷却
      smsCooldownPhone: '',
      smsLogging: false,
      // 登录按钮 60s 冷却（429 是 IP 维度限流，AuthController 的 /send-code 与 /login 两个端点，两个 tab 的登录按钮共用这一计时）
      loginLock: 0,
      loginLockTimer: null,
      // FE-5（docs/四期前端交互规划/FE-5-移动端倒计时锚点化契约）：loginLockUntil 是上面这把闸门的
      // 墙上时钟锚点（ms）——闸门真值改存这里，loginLock 降级为「每秒由锚点现算出来的读数」，判据名一个
      // 都不改（模板禁用态与 loginLockPillText 仍读派生值）。改前是 setInterval 里 -- 自减：H5 后台标签页
      // 会把 interval 压到远慢于 1 秒，回到前台时屏上的数比真实剩余少。形状照 front-partner/pages/verify/verify.vue
      // 的 retryLockUntil + retryLockRemaining（P4-5 S2 已验收的那份设计），本页不另起第三套闸门抽象；
      // 锚点仍只由 api 层 retrySecondsOf 转述的后端秒数换算，页内零推算时长；stop*/onUnload 成对归零：
      // 残留值会让下一实例读到上一实例的数字。
      loginLockUntil: 0,
      // 密码登录表单
      pwdPhone: '',
      pwdPassword: '',
      pwdLogging: false,
      // 登录态复查中（onLoad 时 storage 有 token 才为 true，期间表单区整块隐藏）
      checking: false,
      // 「访问受限」引导态（stores 回 403，原因只列举不断言）：message 为后端原文透出不改写
      forbidden: false,
      forbiddenPhone: '',
      forbiddenMessage: '',
      // F-123：forbiddenReasonText 是 showForbidden 按 data.reason 判好的认句（'' = 未命中，列举式照旧）
      forbiddenReasonText: '',
      // 「重新检查」的 429 冷却剩余秒数（GET /api/partner/stores 是 USER 30 次/分，RateLimit 默认 KeyType.USER）
      // 与 loginLock 分表计时：一个跟登录接口的 IP 维度限流走（与账号无关），一个跟身份判定的用户维度限流走
      // （换账号就换桶）——合并成一个会把两件事的冷却互相污染。落点与写法照原商家端商品列表页（2026-12-25 P12-2 已下线）的 data 字段（429 才起锁）/ startRetryLock 方法。
      // F-23-fix/FF-6 + F-25/P-4：这串描述被商家端连续加行打断过两次，改写成不带行号的具名描述（具名后不挂行号）。
      retryLock: 0,
      retryLockTimer: null,
      // FE-5（docs/四期前端交互规划/FE-5-移动端倒计时锚点化契约）：retryLockUntil 是上面这把闸门的
      // 墙上时钟锚点（ms）——口径与 loginLockUntil 同款：闸门真值改存这里，retryLock 降级为「每秒由锚点
      // 现算出来的读数」，判据名一个都不改（引导态闸门行「Ns后可重新检查」与 restoreSession 的早退判定
      // 仍读派生值）。改前是 setInterval 里 -- 自减：H5 后台标签页会把 interval 压到远慢于 1 秒，回到前台时
      // 屏上的数比真实剩余少。形状照 front-partner/pages/verify/verify.vue 的 retryLockUntil +
      // retryLockRemaining（P4-5 S2 已验收的那份设计），本页不另起第三套闸门抽象；锚点仍只由 api 层
      // retrySecondsOf 转述的后端秒数换算，页内零推算时长；两把锁的锚点各自独立（上面「与 loginLock
      // 分表计时」的边界不变），stop*/onUnload/switchAccount 成对归零：残留值会让下一实例读到上一实例的数字。
      retryLockUntil: 0,
      // P11-48 §5-1：开发环境验证码提示仅非生产环境展示（与 api/config.js 的 NODE_ENV 口径一致）
      devHint: process.env.NODE_ENV !== 'production',
      // P11-48 §1-③：H5 主题切换钮的屏上读数（唯一真源仍在 main.js 的 app_theme storage 与 html.dark 类）
      theme: 'light'
    }
  },
  watch: {
    // 后端发码限流按手机号维度，换号本可立即发码，不该继承上一个号码的冷却：
    // 一旦当前输入与启动倒计时的号码不一致，收掉倒计时让按钮回到可用态
    smsPhone(val) {
      if (this.smsCooldownPhone && (val || '').trim() !== this.smsCooldownPhone) {
        this.stopSmsCountdown()
      }
    }
  },
  onLoad() {
    // 主理人端无游客态：本地已有 token 时先静默复查（能进工作台就直接进，403 就渲染引导态），
    // 否则用户每次冷启都要重新收验证码
    if (this.$store.state.token) this.restoreSession()
  },
  onShow() {
    // FE-5（docs/四期前端交互规划/FE-5-移动端倒计时锚点化契约）：回前台先按墙上时钟锚点重算两把锁的
    // 派生读数，再让后面任何闸门判它（口径照 verify.vue 那段 onShow 首行重算（具名后不挂行号））。隐藏标签页里
    // setInterval 被节流（可低到 1 次/分），锚点一直是准的，但屏上的数会停在最后一次 tick 算出的旧值——
    // 不重算就把「已经到期的锁」继续显示成「还在冷却」，也就会把本可以点的登录/重新检查无谓地挡住。
    // 这里刻意只做重算：本页 onShow 不发请求、无其他闸门判定，避免和 onLoad 的 restoreSession 重复。
    this.loginLock = this.loginLockRemaining()
    this.retryLock = this.retryLockRemaining()
    // P11-48 §1-③：H5 主题切换钮读数按 storage 唯一真源校准
    this.theme = uni.getStorageSync('app_theme') === 'dark' ? 'dark' : 'light'
  },
  onUnload() {
    // 三个计时器全部清理：验证码倒计时、登录按钮冷却、身份复查冷却
    // （H5 下 setInterval 挂在页面实例上，页面销毁不清就会带着上一页的秒数继续跑）
    this.stopSmsCountdown()
    this.stopLoginLock()
    this.stopRetryLock()
    // #ifdef H5
    // 页面级滚轮兜底监听清理（与下方 onReady 的注册配对）
    if (this._pageWheelHandler) {
      document.removeEventListener('wheel', this._pageWheelHandler)
      this._pageWheelHandler = null
    }
    // #endif
  },
  // #ifdef H5
  onReady() {
    // 页面级滚轮兜底：index.html 锁 html,body overflow:hidden 后 PC 滚轮默认滚动失效，手动接管页面滚动
    this._pageWheelHandler = (e) => this.onPageWheel(e)
    document.addEventListener('wheel', this._pageWheelHandler, { passive: false })
  },
  // #endif
  methods: {
    showToast(title) { uni.showToast({ title, icon: 'none', duration: 1500 }) },
    // tab 切换：仅切表单展示，不清已输入内容（验证码倒计时跨 tab 持续）
    switchTab(tab) {
      this.activeTab = tab === 'password' ? 'password' : 'sms'
    },
    // ==================== 验证码登录 ====================
    // 发送验证码：POST /api/auth/send-code，60s 倒计时防重（dev 后端固定验证码 123456）
    async sendSmsCode() {
      if (this.codeSending || this.smsCountdown > 0) return
      const phone = (this.smsPhone || '').trim()
      if (!/^1[3-9]\d{9}$/.test(phone)) { this.showToast('请输入正确的手机号'); return }
      this.codeSending = true
      try {
        await sendCode(phone)
        uni.showToast({ title: '验证码已发送', icon: 'none' })
        // 记号码要在 startSmsCountdown 之后：该函数首行会 stopSmsCountdown 清掉残留计时，先记会被抹掉
        this.startSmsCountdown()
        this.smsCooldownPhone = phone
      } catch (e) {
        // F-123：429 且 data.reason=sms_send_daily_limit（发码日上限，AuthServiceImpl 两支 429 的机读键）时
        // 文案换成日上限认句；60s 频控（sms_send_interval）与 IP 桶（ip_rate_limit）照旧透后端 message。
        // 秒数不走这里：统一由下方发码倒计时那一支取——api 层 retrySecondsOf 取值路径是 data.retryAfterSeconds
        //（不看 reason），日上限支后端已把真值放进该键（AuthServiceImpl 的 dailyLimitRetryAfterSeconds），
        // 故无需页内按 reason 直取
        this.showToast(
          (e && e.code === 429 && e.data && e.data.reason === 'sms_send_daily_limit')
            ? '今日发送次数已达上限，明日再试'
            : (e && e.message) || '网络异常'
        )
        // 429（IP 或手机号维度限流，后端提示原文已 toast 透出）：前端同步进入倒计时，
        // 否则按钮立刻可再点，用户只会连续撞限流；非 429 分支维持原行为（不启动倒计时）。
        // D2（M6）：秒数不再写死——后端 429 信封带 data.retryAfterSeconds（F-123 起 60s 频控与日上限两支也带真值），
        // 转述它让屏上倒计时显示真实等待；取不到真值（网络异常/老信封不带 data）才回落 60，与成功支同一个缺省。
        if (e && e.code === 429) {
          this.startSmsCountdown(retrySecondsOf(e, 60))
          this.smsCooldownPhone = phone
        }
      } finally {
        this.codeSending = false
      }
    },
    // 发码倒计时：期间「获取验证码」置灰防重。
    // D2（M6）：支持入参 seconds——429 分支传后端真值（缺省 60），屏上读数走 resendPillText（「Ns后重发」）。
    startSmsCountdown(seconds) {
      this.stopSmsCountdown()
      this.smsCountdown = (Number(seconds) > 0 ? Number(seconds) : 60)
      this.smsTimer = setInterval(() => {
        this.smsCountdown--
        if (this.smsCountdown <= 0) this.stopSmsCountdown()
      }, 1000)
    },
    stopSmsCountdown() {
      if (this.smsTimer) { clearInterval(this.smsTimer); this.smsTimer = null }
      this.smsCountdown = 0
      this.smsCooldownPhone = ''
    },
    // 登录按钮冷却：与验证码倒计时分表计时（一个跟手机号/IP 的发码限流走，一个跟登录接口的 IP 限流走）
    // F-23-fix/FF-5：秒数不再裸写 60，改由 retrySecondsOf(err, RETRY_FALLBACK_SECONDS) 转述后端 data.retryAfterSeconds
    // （POST /api/auth/login 与 /login-password 同档 @RateLimit(IP, limit=5, windowSeconds=60)，
    // AuthController 的 /login 与 /login-password 两个端点），取不到真值才回落页内 RETRY_FALLBACK_SECONDS=60。
    // 入参 err 由两个 429 分支透传，闸门判定仍是 loginLock > 0（未动）。
    startLoginLock(err) {
      this.stopLoginLock()
      // FE-5：闸门真值改存墙上时钟锚点 loginLockUntil，秒数只由它派生（形状照 verify.vue 的
      // 「retryLockUntil = Date.now() + retrySecondsOf(...) * 1000」+ 立刻取一次派生值）。
      // 秒数唯一出处仍是 api 层 retrySecondsOf（上面 F-23-fix/FF-5 那条纪律一字未动），页内零推算时长。
      this.loginLockUntil = Date.now() + retrySecondsOf(err, RETRY_FALLBACK_SECONDS) * 1000
      this.loginLock = this.loginLockRemaining()
      this.loginLockTimer = setInterval(() => {
        // tick 只换算派生值，不再有 -- 自减：后台标签页把 interval 压慢时，回来那一次 tick
        // 直接从墙上时钟重算，读数与真实剩余一致（改前是「少了几十秒」的那一类偏差）
        this.loginLock = this.loginLockRemaining()
        if (this.loginLock <= 0) this.stopLoginLock()
      }, 1000)
    },
    // 登录闸门锚点 → 剩余秒数：只从墙上时钟现算，到期回 0（0 同时是模板禁用态与两个 429 分支
    // 之外所有闸门隐掉冷却态的判据）。屏上的数、按钮的判定、loginLockPillText 用的是同一个来源，
    // 不存在「两处数互相矛盾」
    loginLockRemaining() {
      if (!(this.loginLockUntil > 0)) return 0
      return Math.max(0, Math.ceil((this.loginLockUntil - Date.now()) / 1000))
    },
    stopLoginLock() {
      if (this.loginLockTimer) { clearInterval(this.loginLockTimer); this.loginLockTimer = null }
      // FE-5：锚点与读数成对归零（残值会让下一实例的闸门/读数从上一实例那里读出来）
      this.loginLockUntil = 0
      this.loginLock = 0
    },
    // 「重新检查」的 429 冷却（照 login.vue 母版 loginLock 的秒级禁用范式 + 原商家端商品列表页，2026-12-25 P12-2 已下线，其 startRetryLock 命名）
    // F-23/FP-1：入参改为 catch 到的错误对象，起锁秒数由 retrySecondsOf 转述后端真值，取不到才回落本地 60
    startRetryLock(err) {
      this.stopRetryLock()
      // FE-5：与 loginLock 同一形状——闸门真值改存墙上时钟锚点 retryLockUntil，retryLock 只是派生读数，
      // 两把锁各挂各的桶（上面「与 loginLock 分表计时」的边界一字未动：这里只改「数是怎么算出来的」，
      // 不改「谁起谁停谁归零」）。秒数唯一出处仍是 api 层 retrySecondsOf（上面 F-23/FP-1 那条纪律一字未动），
      // 页内零推算时长。
      this.retryLockUntil = Date.now() + retrySecondsOf(err, RETRY_FALLBACK_SECONDS) * 1000
      this.retryLock = this.retryLockRemaining()
      this.retryLockTimer = setInterval(() => {
        // tick 只换算派生值，不再有 -- 自减：后台标签页把 interval 压慢时，回来那一次 tick
        // 直接从墙上时钟重算，读数与真实剩余一致（改前是「少了几十秒」的那一类偏差）
        this.retryLock = this.retryLockRemaining()
        if (this.retryLock <= 0) this.stopRetryLock()
      }, 1000)
    },
    // 「重新检查」闸门锚点 → 剩余秒数：只从墙上时钟现算，到期回 0（0 同时是引导态闸门行与
    // restoreSession 早退判定隐掉冷却态的判据）。屏上的数与两处判定用同一个来源，不存在「两处数互相矛盾」
    retryLockRemaining() {
      if (!(this.retryLockUntil > 0)) return 0
      return Math.max(0, Math.ceil((this.retryLockUntil - Date.now()) / 1000))
    },
    stopRetryLock() {
      if (this.retryLockTimer) { clearInterval(this.retryLockTimer); this.retryLockTimer = null }
      // FE-5：锚点与读数成对归零（残值会让下一实例的闸门/读数从上一实例那里读出来）
      this.retryLockUntil = 0
      this.retryLock = 0
    },
    // 验证码登录：POST /api/auth/login 只负责拿 token，身份判定交 afterToken → resolveIdentity
    async loginBySms() {
      if (this.smsLogging || this.loginLock > 0) return
      const phone = (this.smsPhone || '').trim()
      if (!/^1[3-9]\d{9}$/.test(phone)) { this.showToast('请输入正确的手机号'); return }
      const code = (this.smsCode || '').trim()
      if (!code) { this.showToast('请输入验证码'); return }
      this.smsLogging = true
      try {
        const res = await login(phone, code)
        const data = (res && res.data) || {}
        if (!data.token) { this.showToast('登录异常，请重试'); return }
        await this.afterToken(data.token, data.user && data.user.phone ? data.user.phone : phone)
      } catch (e) {
        this.showToast((e && e.message) || '网络异常')
        // 429：后端 IP 维度 5 次/分（AuthController 的 /login 端点），toast 透出的即是「操作过于频繁，请稍后再试」人话原文，
        // 前端同步锁定登录按钮（F-23-fix/FF-5：秒数转述后端真值，e 必须透传给 startLoginLock），
        // 避免连点继续撞限流窗；非 429 分支行为不变
        if (e && e.code === 429) this.startLoginLock(e)
      } finally {
        // M20（D3）：复位必须在 afterToken 之后——afterToken 里还有一次 GET /api/partner/stores，
        // 在飞期间按钮若已解禁，同帧双击会再发一次登录请求。放 finally 覆盖成功/失败/异常三条路。
        this.smsLogging = false
      }
    },
    // 密码登录：POST /api/auth/login-password（未设密码时后端 code:400 且 message 人话透出，直接 toast）
    async loginWithPassword() {
      if (this.pwdLogging || this.loginLock > 0) return
      const phone = (this.pwdPhone || '').trim()
      if (!/^1[3-9]\d{9}$/.test(phone)) { this.showToast('请输入正确的手机号'); return }
      const password = this.pwdPassword || ''
      if (password.length < 6 || password.length > 20) { this.showToast('请输入6-20位密码'); return }
      this.pwdLogging = true
      try {
        const res = await loginPassword(phone, password)
        const data = (res && res.data) || {}
        if (!data.token) { this.showToast('登录异常，请重试'); return }
        await this.afterToken(data.token, data.user && data.user.phone ? data.user.phone : phone)
      } catch (e) {
        this.showToast((e && e.message) || '网络异常')
        // 429 同验证码通道：IP 维度限流不分登录方式，锁定的是两个 tab 共用的登录按钮
        // F-23-fix/FF-5：这里也要把 e 透传下去，否则 startLoginLock 收到 undefined、只能回落 60
        if (e && e.code === 429) this.startLoginLock(e)
      } finally {
        // M20（D3）：同验证码通道，afterToken 在飞期间保持禁用
        this.pwdLogging = false
      }
    },
    // ==================== 拿到 token 后落 store，再交唯一判定处 ====================
    // token 必须先落 store（请求层从 storage 读它注入 Bearer 头），再做身份判定。
    async afterToken(token, phone) {
      this.$store.commit('setToken', token)
      // 登录身份（手机号）与 token 同点持久化：冷启动 403 时引导文案要有可指代的账号（母版 P1-3 同款）
      this.$store.commit('setLoginPhone', phone || '')
      await this.resolveIdentity(phone)
    },
    // ==================== 身份判定与文案分流的唯一落点（§4：两处调用、一处判定） ====================
    // 调用方只有两个：afterToken（登录成功那一刻）与 restoreSession（冷启复查 / 引导态「重新检查」）。
    // GET /api/partner/stores 的四条分支（三分支 + 限流）：
    // - 200 且数组非空 → 有可用门店 → reLaunch 工作台（多店也进同一个工作台，切换归 Step 6/7）
    // - 200 但数组为空 → 后端集合为空时直接回 403（走不到这里），仍按「受限」渲染引导态、绝不放行：
    //   这是防契约漂移的兜底闸，与母版原商家端工作台页（2026-12-25 P12-2 已下线）的 loadMe 那道闸（管的是「已有 token 却拿到没有角色的空响应，也不当 ready 放行」）同口径（F-25/P-4 重测）
    // - 403（归属集合为空或账号受限，两种原因同一枚码）→ 渲染引导态 + 透出后端原文，停在登录页，不清登录态也不跳工作台
    // - 401（token 失效）→ 请求层 rejectUnauthorized 已清 partner_token 并回登录页，本页清态停留让用户重登
    // - 429（USER 30 次/分撞限流）→ 人话文案 + retryLock 秒级冷却，不当成「受限」误判
    // - 其余（网络异常/400/500）→ toast 透出后端原文，不清 token（用户可停在表单重试，不必重收验证码）
    async resolveIdentity(phone) {
      try {
        const res = await getPartnerStores()
        const list = (res && Array.isArray(res.data)) ? res.data : []
        if (!list.length) {
          // 兜底闸的文案也只说数据事实（响应里没有可用门店），不替账号状态下结论（D1）
          this.showForbidden(phone, '账号已登录，但未返回可用的自提点')
          return
        }
        uni.showToast({ title: '登录成功', icon: 'success' })
        uni.reLaunch({ url: WORKSPACE_PAGE })
      } catch (e) {
        const code = Number((e && e.code) || 0)
        if (code === 403) {
          // F-123：第三个实参透传 403 data.reason 机读原因，showForbidden 内按白名单换认句
          this.showForbidden(phone, e.message, e.data && e.data.reason)
          return
        }
        if (code === 401) {
          // 刚拿到的 token 立刻被判 401（后端拒绝/时间异常）：请求层已清态，这里同步清 store 并留在本页重新登录
          this.$store.commit('clearToken')
          this.showToast('登录状态已失效，请重新登录')
          return
        }
        if (code === 429) {
          // F-23-fix/FF-2：起锁先于 toast——这一顺序本批一步未动（startRetryLock 仍先把后端真值写进 this.retryLock）。
          // F-28.5 路 A（X-5 + X-8）：toast 改用 coolingText 无参整句。改前这里「点得太快了，请 N 秒后再刷新」是全端
          // 唯一一支中文「秒」制、也是同屏两处各报一次同一把读侧锁的源头（快照值与引导态闸门行的实时值，即 X-10 判过
          // 的那个「两个读数」）——现在本页读侧带数处只剩引导态闸门行「Ns后可重新检查」一处，toast 只说事不说数。
          // （商家端同类 toast 的数早被 FF-1 摘掉，本页这次跟齐同一纪律；归因与闸门判定逻辑零改动。）
          this.startRetryLock(e)
          this.showToast(coolingText())
          return
        }
        this.showToast((e && e.message) || '网络异常')
      }
    },
    // 403 引导态渲染（token 保留：这是「账号能登但当前受限」，不是登录失效）
    // F-123：判据仍只有 showForbidden 一处（不新造第二套 403 状态），认句在此按 data.reason 一次性判好——
    // reason 命中白名单（no_store / user_banned）时说明行整句换成认句（主语自带「该账号」，
    // 不再拼 forbiddenPhone 前缀，避免「当前账号…该账号…」主语重复），取不到/未知 reason 时
    // forbiddenReasonText 为空串、模板回落 D1 列举式整句逐字（向后兼容老信封）；
    // 后端 message 原文仍由 guide-tip 行原样透出
    showForbidden(phone, message, forbiddenReason) {
      const r = (forbiddenReason && typeof forbiddenReason === 'string') ? forbiddenReason : ''
      let reasonText = ''
      if (r === 'no_store') reasonText = '该账号名下没有门店'
      else if (r === 'user_banned') reasonText = '该账号已被封禁'
      this.checking = false
      this.forbidden = true
      this.forbiddenPhone = phone || ''
      this.forbiddenMessage = (typeof message === 'string' ? message : '').trim()
      this.forbiddenReasonText = reasonText
    },
    // 「去申请入驻」：pages/apply/apply 已在 pages.json 注册（F-18.19 交付），这里是真跳转。
    // 引导态其余分支（保留 token、换账号）一律不动——本页 403 的语义是「登录成功、但工作台还不对其开放」，
    // 无门店归属那一支的下一步正是这张表单，跳过去比 toast 诚实；账号受限支同样可先提交/查看申请。
    goStoreApply() {
      uni.navigateTo({ url: APPLY_PAGE })
    },
    // 换个账号：清登录态 + 复位表单（403 保留的 token 在这里才清，避免下一个账号串上一账号的态）
    switchAccount() {
      this.$store.commit('clearToken')
      // 发码倒计时按手机号维度计时（AuthServiceImpl 的 sendCode 限流段，具名后不挂行号），换号本可立即发码，不能拿上一个号码的计时拦新号；
      // retryLock 是 stores 接口的 USER 维度限流（RateLimit KeyType.USER 默认），换账号即换桶，同样收起；
      // loginLock 是 IP 维度限流、与账号无关，故保留不清（清了也只是让用户再撞一次 429）
      this.stopSmsCountdown()
      this.stopRetryLock()
      this.forbidden = false
      this.forbiddenPhone = ''
      this.forbiddenMessage = ''
      this.forbiddenReasonText = ''
      this.smsPhone = ''
      this.smsCode = ''
      this.pwdPhone = ''
      this.pwdPassword = ''
      this.switchTab('sms')
    },
    // ==================== 本地 token 复查（已登录用户免重复登录） ====================
    // 判定本体不在这里写：只负责「置复查中 → 交 resolveIdentity → 收起复查中」，
    // 分支结论（进工作台 / 渲染引导态 / 清态 / 冷却）全部由 resolveIdentity 一家给。
    async restoreSession() {
      if (this.retryLock > 0) return // 冷却期内的兜底守卫：模板已置灰，这里防脚本级连点
      this.checking = true
      try {
        await this.resolveIdentity(this.$store.state.loginPhone)
      } finally {
        // 403 时 resolveIdentity 已在 showForbidden 里收起 checking；其余分支（工作台已在 reLaunch 路上、
        // 401/429/网络异常停在表单）在这里统一收起，不卡死在「校验中」
        this.checking = false
      }
    },
    // P11-48 §1-③：H5 主题切换钮（写档与切 .dark 收在 main.js 的 window.__setAppTheme，本页只算目标值并同步屏上读数）
    toggleTheme() {
      const next = this.theme === 'dark' ? 'light' : 'dark'
      if (typeof window !== 'undefined' && typeof window.__setAppTheme === 'function') {
        window.__setAppTheme(next)
      }
      this.theme = next
    },
    // ==================== H5 页面滚轮兜底 ====================
    // #ifdef H5
    // 两道守卫缺一不可（照 verify.vue 的 onPageWheel 与其上方的守卫说明注释）——P11-19 照 verify 模式补齐（轮4 审计 P-4）：
    // ① 栈顶守卫：监听挂在 document 上，navigateTo/reLaunch 都不保证触发本页 onUnload，
    //    栈里多挂一份 handler 就会一次滚两倍（goStoreApply 是真 navigateTo，同样压栈污染）。
    // ② 弹层与表单控件放行：picker/modal/toast 以及表单 input 上的滚轮归控件，不能 preventDefault 抢走。
    onPageWheel(e) {
      // getCurrentPages 在卸载竞态下可能拿不到栈，拿不到就不接管滚动——绝不能在这里 preventDefault 把滚轮吞掉
      let pages = []
      try {
        pages = getCurrentPages() || []
      } catch (err) {
        return
      }
      if (!pages.length || (pages[pages.length - 1] && pages[pages.length - 1].route) !== PAGE_ROUTE) return
      const t = e.target
      const el = t && t.nodeType === 1 ? t : (t && t.parentElement)
      if (el && typeof el.closest === 'function'
        && el.closest('.uni-actionsheet, .uni-modal, .uni-toast, .uni-sample-toast, .uni-picker-container, textarea, input, uni-textarea, uni-input')) {
        return
      }
      e.preventDefault()
      document.body.scrollTop += e.deltaY
    }
    // #endif
  },
  // 两枚按钮上的时长短式：句式生成在 api 层的 cooldownPillText / resendPillText，本轮把页内三处裸拼
  // （发码按钮的「Ns后重发」+ 两个 tab 登录按钮的「Ns后可重试」）收了进来。
  // 为什么是 computed 而不是让模板直接调 import 进来的函数：uni-app H5（Vue3）的模板表达式只在组件
  // 实例作用域求值，模块级 import 的名字在 <template> 里读不到——商家端登录页母版就是这套 computed 形状。
  // 为什么这个块放在 methods 之后（母版把它放在 watch 之后）：workspace 的 429 冷却段头注按方法名点名了本页
  // methods 里的 startRetryLock（实测它只点名、不带行号，谈不上「漂」，但插到 methods 之前会让那次点名在本页里跨块来回找）；Vue 不关心 options 键的先后顺序。
  // 数值一律不动：smsCountdown 仍是「1 分钟 1 码」的业务节奏，走 resendPillText（动词是重发不是重试）；
  // loginLock 仍是 retrySecondsOf 转述的后端真值。两把锁各写在自己那一枚按钮上，控件本身就是归因。
  // 读数变化只在越过 60 那一档：loginLock 回落到 60 时仍出「60s后可重试」（F-38.3 把分档线含 60，为的是与同屏模板短标签逐字同形）；
  // <60 时两个函数的输出与改前的裸拼逐字相同，发码按钮仍是「60s后重发」。
  computed: {
    smsResendPillText() {
      return resendPillText(this.smsCountdown)
    },
    loginLockPillText() {
      return cooldownPillText(this.loginLock)
    }
  }
}
</script>

<style scoped>
/* P11-48 三端登录页重设计（主理人端，docs/十一期规划/P11-48-三端登录页重设计契约.md §1~§4）：
   深绿渐变门厅（--c-login-grad-*）+ 随主题的表单区（--c-card）+ 主色 --c-primary。
   P9-1/P9-2 双主题不变量保留：色值全部走 var(--c-*)（两组变量定义在 App.vue 的 :root / :root.dark）；
   字面值只留主色底上的白字 #FFFFFF（两主题同值，不随主题换色） */
.login-page {
  position: relative;
  min-height: 100vh;
  background-color: var(--c-bg);
  box-sizing: border-box;
  padding: 0 0 60rpx;
}

/* ==================== 1. 品牌门厅（P11-48 §1-①） ==================== */
/* P11-48 验收修订：门厅 560rpx 是圆环「配送路线」插画与标题文字不相交的下限（440rpx 时大环压字），改前实测间隙为负 */
.hero {
  position: relative;
  overflow: hidden;
  height: 560rpx;
  padding: 32rpx 40rpx 0;
  box-sizing: border-box;
  background: linear-gradient(160deg, var(--c-login-grad-0) 0%, var(--c-login-grad-1) 55%, var(--c-login-grad-2) 100%);
}
.hero::before {
  content: '';
  position: absolute;
  top: 0;
  left: 0;
  right: 0;
  bottom: 0;
  background-image: radial-gradient(rgba(255, 255, 255, 0.10) 1px, transparent 1.2px);
  background-size: 24rpx 24rpx;
  opacity: 0.5;
  pointer-events: none;
}
.hero-top {
  position: relative;
  z-index: 2;
  display: flex;
  align-items: center;
  justify-content: space-between;
}
.hero-brand {
  display: flex;
  align-items: center;
}
.hero-mark {
  width: 72rpx;
  height: 72rpx;
  flex-shrink: 0;
  display: flex;
  align-items: center;
  justify-content: center;
  border-radius: 20rpx;
  background-color: rgba(255, 255, 255, 0.14);
  border: 1rpx solid rgba(255, 255, 255, 0.28);
  box-sizing: border-box;
}
.hero-mark-text {
  font-size: 36rpx;
  font-weight: 700;
  color: #FFFFFF;
  line-height: 1;
}
.hero-name {
  margin-left: 16rpx;
  font-size: 30rpx;
  font-weight: 700;
  color: #FFFFFF;
  line-height: 1.2;
}
.hero-fresh {
  margin-left: 4rpx;
  font-size: 26rpx;
  font-weight: 800;
  color: var(--c-login-accent);
  line-height: 1.2;
}
.hero-pill {
  margin-left: 14rpx;
  padding: 2rpx 14rpx;
  border-radius: 999rpx;
  background-color: rgba(255, 255, 255, 0.12);
  border: 1rpx solid rgba(255, 255, 255, 0.30);
  font-size: 22rpx;
  color: #FFFFFF;
  line-height: 1.4;
}
.hero-copy {
  position: relative;
  z-index: 2;
  margin-top: 64rpx;
  max-width: 78%;
}
.hero-eyebrow {
  display: flex;
  align-items: center;
  margin-bottom: 14rpx;
}
.hero-eyebrow-bar {
  width: 32rpx;
  height: 3rpx;
  border-radius: 2rpx;
  background-color: var(--c-login-accent);
  margin-right: 12rpx;
  flex-shrink: 0;
}
.hero-eyebrow-text {
  font-size: 22rpx;
  letter-spacing: 0.2em;
  color: rgba(255, 255, 255, 0.62);
  line-height: 1.3;
}
.hero-title {
  display: flex;
  flex-direction: column;
}
.hero-title-line {
  display: block;
  font-size: 44rpx;
  font-weight: 700;
  line-height: 1.3;
  letter-spacing: -0.01em;
  color: #FFFFFF;
}

/* 线稿插画「配送路线」：同心圆环 + 门店标记 + 虚线斜向路线 + 流动小点 + 终点标记（P11-48 §1-①） */
.hero-art {
  position: absolute;
  right: 0;
  bottom: 0;
  width: 400rpx;
  height: 300rpx;
  overflow: hidden;
  pointer-events: none;
  z-index: 1;
}
.hero-ring {
  position: absolute;
  border-radius: 50%;
  box-sizing: border-box;
}
.hero-ring-1 {
  left: 30rpx;
  top: 214rpx;
  width: 100rpx;
  height: 100rpx;
  border: 2rpx solid rgba(255, 255, 255, 0.50);
}
.hero-ring-2 {
  left: -15rpx;
  top: 169rpx;
  width: 190rpx;
  height: 190rpx;
  border: 2rpx solid rgba(255, 255, 255, 0.36);
}
.hero-ring-3 {
  left: -60rpx;
  top: 124rpx;
  width: 280rpx;
  height: 280rpx;
  border: 2rpx solid rgba(255, 255, 255, 0.24);
}
.hero-ring-4 {
  left: -105rpx;
  top: 79rpx;
  width: 370rpx;
  height: 370rpx;
  border: 2rpx solid rgba(255, 255, 255, 0.13);
}
.hero-route {
  position: absolute;
  left: 80rpx;
  top: 263rpx;
  width: 260rpx;
  height: 0;
  border-top: 3rpx dashed rgba(255, 255, 255, 0.60);
  transform: rotate(-34deg);
  transform-origin: 0 50%;
  z-index: 1;
}
.hero-dot {
  position: absolute;
  left: 0;
  top: -6rpx;
  width: 10rpx;
  height: 10rpx;
  border-radius: 50%;
  background-color: #FFFFFF;
  opacity: 0.9;
  animation: hero-travel 5s linear infinite;
}
.hero-store {
  position: absolute;
  left: 58rpx;
  top: 242rpx;
  width: 44rpx;
  height: 44rpx;
  border-radius: 12rpx;
  border: 3rpx solid rgba(255, 255, 255, 0.88);
  box-sizing: border-box;
  z-index: 2;
}
.hero-store::after {
  content: '';
  position: absolute;
  left: 50%;
  top: 50%;
  width: 10rpx;
  height: 10rpx;
  margin: -5rpx 0 0 -5rpx;
  border-radius: 50%;
  background-color: #FFFFFF;
}
.hero-end {
  position: absolute;
  left: 276rpx;
  top: 99rpx;
  width: 40rpx;
  height: 40rpx;
  border-radius: 50%;
  border: 3rpx solid rgba(255, 255, 255, 0.92);
  box-sizing: border-box;
  z-index: 2;
}
.hero-end::after {
  content: '';
  position: absolute;
  left: 50%;
  top: 50%;
  width: 10rpx;
  height: 10rpx;
  margin: -5rpx 0 0 -5rpx;
  border-radius: 50%;
  background-color: var(--c-login-accent);
}
@keyframes hero-travel {
  0% {
    transform: translateX(0);
    opacity: 0;
  }
  12% {
    opacity: 0.9;
  }
  88% {
    opacity: 0.9;
  }
  100% {
    transform: translateX(250rpx);
    opacity: 0;
  }
}

/* ==================== 1.1 H5 主题切换钮（P11-48 §1-③，仅 H5 模板内渲染） ==================== */
.theme-btn {
  width: 64rpx;
  height: 64rpx;
  flex-shrink: 0;
  display: flex;
  align-items: center;
  justify-content: center;
  border-radius: 50%;
  background-color: rgba(255, 255, 255, 0.12);
  border: 1rpx solid rgba(255, 255, 255, 0.28);
  box-sizing: border-box;
}
/* 浅色档显示月亮：36rpx 白圆叠一枚向右下偏移 10rpx 的门厅色圆遮出月牙 */
.theme-moon {
  position: relative;
  width: 36rpx;
  height: 36rpx;
  border-radius: 50%;
  background-color: #FFFFFF;
  overflow: hidden;
}
.theme-moon::after {
  content: '';
  position: absolute;
  left: 10rpx;
  top: 10rpx;
  width: 36rpx;
  height: 36rpx;
  border-radius: 50%;
  background-color: var(--c-login-grad-1);
}
/* 深色档显示太阳：中心 20rpx 白色实心圆 + 四条 2rpx×12rpx 白色小条（0°/45°/90°/135°，每条两端各露一半）：
   用 4 根穿过圆心的 2rpx×44rpx 白色条，圆心层压在其上遮掉中段 20rpx，两端各露 12rpx 成 8 道光 */
.theme-sun {
  position: relative;
  width: 44rpx;
  height: 44rpx;
}
.theme-sun-core {
  position: absolute;
  left: 50%;
  top: 50%;
  width: 20rpx;
  height: 20rpx;
  margin: -10rpx 0 0 -10rpx;
  border-radius: 50%;
  background-color: #FFFFFF;
  z-index: 2;
}
.theme-sun-ray {
  position: absolute;
  left: 50%;
  top: 50%;
  width: 2rpx;
  height: 44rpx;
  margin: -22rpx 0 0 -1rpx;
  background-color: #FFFFFF;
  z-index: 1;
}
.theme-sun-ray-0 {
  transform: rotate(0deg);
}
.theme-sun-ray-1 {
  transform: rotate(45deg);
}
.theme-sun-ray-2 {
  transform: rotate(90deg);
}
.theme-sun-ray-3 {
  transform: rotate(135deg);
}

/* ==================== 2. 表单区卡片（P11-48 §1-②） ==================== */
.sheet {
  position: relative;
  z-index: 3;
  margin: -72rpx 24rpx 0;
  padding: 40rpx 32rpx 48rpx;
  background-color: var(--c-card);
  border-radius: 32rpx;
  border: 1rpx solid var(--c-border);
  box-shadow: 0 8rpx 24rpx var(--c-shadow);
  animation: sheet-up 420ms cubic-bezier(0.16, 1, 0.3, 1) both;
}
@keyframes sheet-up {
  from {
    opacity: 0;
    transform: translateY(16rpx);
  }
  to {
    opacity: 1;
    transform: translateY(0);
  }
}

/* ==================== 2.1 复查中 / 访问受限引导态（P11-48 §1-②，落在表单区内） ==================== */
/* 复查卡与引导卡沿用 common.css 的 .card .guide-card 一族，此处只做位置与对齐覆盖 */
.sheet .checking-card {
  margin: 0;
  display: flex;
  justify-content: center;
}
.checking-text {
  font-size: 26rpx;
  color: var(--c-text-3);
  line-height: 1.6;
}
.sheet .guide-card {
  margin: 0;
}
.sheet .guide-title,
.sheet .guide-text {
  align-self: stretch;
  text-align: left;
}
/* 后端 403 原文透出的一行：小字弱化红（危险语义 var(--c-danger)），与本页自撰文案区分开（避免用户以为是前端编的原因） */
.sheet .guide-tip {
  align-self: stretch;
  font-size: 22rpx;
  color: var(--c-danger);
  opacity: 0.75;
  line-height: 1.5;
  text-align: left;
}
.sheet .guide-card .btn-main {
  margin-top: 16rpx;
}
/* 429 冷却中的「重新检查」：同形状置灰不可点（点击已在模板里按 retryLock 分流） */
.guide-link-cooling {
  color: var(--c-text-4);
}
/* 换个账号是次级出口：不与「重新检查」抢视觉权重 */
.guide-link-plain {
  color: var(--c-text-3);
}

/* ==================== 3. 分段页签（P11-48 §1-② 替代下划线页签） ==================== */
.seg {
  display: flex;
  background-color: var(--c-fill);
  border-radius: 999rpx;
  padding: 6rpx;
}
.seg-item {
  flex: 1;
  height: 68rpx;
  display: flex;
  align-items: center;
  justify-content: center;
  border-radius: 999rpx;
}
.seg-item-active {
  background-color: var(--c-card);
  box-shadow: 0 2rpx 8rpx var(--c-shadow);
}
.seg-text {
  font-size: 28rpx;
  color: var(--c-text-3);
}
.seg-text-active {
  color: var(--c-text);
  font-weight: 700;
}

/* ==================== 4. 登录表单（P11-48 §1-②：标签在上 + 圆角输入框） ==================== */
.login-form {
  margin-top: 32rpx;
}
.field-group + .field-group {
  margin-top: 24rpx;
}
.field-label {
  display: block;
  margin-bottom: 12rpx;
  font-size: 24rpx;
  font-weight: 600;
  color: var(--c-text-2);
}
.field-row {
  display: flex;
  align-items: center;
}
.field {
  display: flex;
  align-items: center;
  height: 88rpx;
  border-radius: 20rpx;
  background-color: var(--c-fill);
  border: 1rpx solid var(--c-border);
  padding: 0 24rpx;
  box-sizing: border-box;
}
.field-flex {
  flex: 1;
  min-width: 0;
}
.field-input {
  flex: 1;
  min-width: 0;
  height: 88rpx;
  line-height: 88rpx;
  font-size: 30rpx;
  color: var(--c-text);
}
.btn-send {
  flex-shrink: 0;
  margin: 0 0 0 16rpx;
  padding: 0 28rpx;
  height: 72rpx;
  line-height: 72rpx;
  display: flex;
  align-items: center;
  justify-content: center;
  background-color: var(--c-primary-soft);
  color: var(--c-primary);
  font-size: 24rpx;
  font-weight: 600;
  border: none;
  border-radius: 999rpx;
  box-sizing: border-box;
}
.btn-send.btn-send-disabled {
  background-color: var(--c-fill);
  color: var(--c-text-3);
}
.dev-hint {
  display: block;
  margin-top: 20rpx;
  font-size: 24rpx;
  color: var(--c-text-3);
  line-height: 1.6;
  text-align: left;
}
.form-hint {
  display: block;
  margin: 0;
  font-size: 22rpx;
  color: var(--c-text-3);
  line-height: 1.7;
  text-align: left;
}
/* 提示位于登录按钮下方时与上方拉开间距 */
.form-hint-loose {
  margin-top: 24rpx;
}
/* 登录按钮：.btn-main 基类来自 common.css，本页用 .login-submit 覆盖（P11-48 §1-②） */
.btn-main.login-submit {
  width: 100%;
  height: 88rpx;
  line-height: 88rpx;
  margin-top: 40rpx;
  padding: 0;
  display: flex;
  align-items: center;
  justify-content: center;
  background-color: var(--c-primary);
  color: #FFFFFF;
  font-size: 32rpx;
  font-weight: 700;
  border: none;
  border-radius: 20rpx;
  box-sizing: border-box;
}
.btn-main.login-submit.btn-disabled {
  background-color: var(--c-primary-disabled);
  color: #FFFFFF;
}
.btn-main.login-submit.btn-disabled:active,
.btn-main.login-submit.btn-disabled.button-hover {
  background-color: var(--c-primary-disabled);
  color: rgba(255, 255, 255, 0.9);
}

/* P11-48 §2 尊重减弱动态效果偏好（小程序忽略） */
@media (prefers-reduced-motion: reduce) {
  .hero-dot {
    animation: none;
    opacity: 0;
  }
  .sheet {
    animation: none;
  }
}

/* P11-48 §4 宽屏限宽居中不破相（小程序忽略） */
@media (min-width: 768px) {
  .login-page {
    max-width: 480px;
    margin: 0 auto;
  }
}
</style>

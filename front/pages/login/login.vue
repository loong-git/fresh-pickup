<template>
  <view class="login-page">
    <!-- ==================== 1. 品牌门厅（P11-48） ==================== -->
    <view class="hero">
      <!-- C11 返回：有页面栈回上一页；深链直达无栈时 reLaunch 回首页（P11-48 置于门厅左上与品牌行同行） -->
      <view class="hero-top">
        <view class="login-back" @click="onBack"><text class="login-back-icon">‹</text></view>
        <view class="hero-brand">
          <view class="hero-mark"><text class="hero-mark-text">鲜</text></view>
          <text class="hero-name">生鲜配送</text>
          <text class="hero-fresh">·鲜</text>
          <text class="hero-pill">买菜</text>
        </view>
      </view>

      <view class="hero-copy">
        <view class="hero-eyebrow">
          <view class="hero-eyebrow-bar"></view>
          <text class="hero-eyebrow-text">生鲜配送</text>
        </view>
        <view class="hero-title">
          <text class="hero-title-line">登录一下，</text>
          <text class="hero-title-line">新鲜好菜送到自提点。</text>
        </view>
      </view>

      <!-- 线稿插画「配送路线」：纯 CSS 装饰，不拦截点击（P11-48） -->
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

    <!-- ==================== 2. 表单区（P11-48） ==================== -->
    <view class="sheet">
      <!-- ==================== 0. 邀请横幅（F-01/F-05：链接带 invite 参数进入时展示；仅验证码登录提交时随请求携带） ==================== -->
      <view class="invite-banner" v-if="inviteCode">
        <view class="invite-banner-icon"><text class="invite-banner-icon-text">礼</text></view>
        <view class="invite-banner-texts">
          <text class="invite-banner-title">好友邀请你注册，去领券中心领新人见面礼</text>
          <text class="invite-banner-sub">已携带邀请码 {{ inviteCode }}，注册后到「领券中心」领取</text>
        </view>
      </view>

      <!-- ==================== 2. 分段页签（P11-48 替代下划线页签） ==================== -->
      <view class="seg">
        <view class="seg-item" :class="{ 'seg-item-active': activeTab === 'sms' }" @click="switchTab('sms')">
          <text class="seg-text" :class="{ 'seg-text-active': activeTab === 'sms' }">验证码登录</text>
        </view>
        <view class="seg-item" :class="{ 'seg-item-active': activeTab === 'password' }" @click="switchTab('password')">
          <text class="seg-text" :class="{ 'seg-text-active': activeTab === 'password' }">密码登录</text>
        </view>
      </view>

      <!-- ==================== 3. 验证码登录表单 ==================== -->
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
            ><text>{{ codeSending ? '发送中…' : (smsCountdown > 0 ? smsCountdown + 's后重发' : '获取验证码') }}</text></button>
          </view>
        </view>
        <text class="dev-hint" v-if="devHint">开发环境验证码固定为 123456</text>
        <button class="btn-main" :class="{ 'btn-main-disabled': smsLogging }" :disabled="smsLogging" @click="loginBySms"><text>{{ smsLogging ? '登录中…' : '登录' }}</text></button>
        <text class="form-hint form-hint-loose">未注册手机号验证通过后将自动注册</text>
      </view>

      <!-- ==================== 4. 密码登录表单 ==================== -->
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
        <button class="btn-main" :class="{ 'btn-main-disabled': pwdLogging }" :disabled="pwdLogging" @click="loginWithPassword"><text>{{ pwdLogging ? '登录中…' : '登录' }}</text></button>
        <text class="form-hint form-hint-loose">还没有密码？先用验证码登录，之后到「我的 → 账号安全」设置</text>
        <text class="form-hint">忘记密码？登录后到「我的 → 账号安全」重新设置</text>
      </view>
    </view>
  </view>
</template>

<script>
// 独立登录页（多多买菜风格）：验证码登录 / 密码登录双 tab。
// 登录成功写入的 setUser commit 字段与首页 payFromCart→登录响应字段口径一致（payFromCart 本身只跳本页不 commit）；
// 跳转遵循全站约定：带 redirect 参数（encodeURIComponent 后的页面路径）时解码回跳，否则 reLaunch 回首页。
import { sendCode, login, loginByPassword } from '@/api/index.js'

export default {
  data() {
    return {
      activeTab: 'sms', // 当前 tab：'sms' 验证码登录 | 'password' 密码登录
      redirect: '', // onLoad 传入的 redirect 原串，跳转时才解码（非法编码兜底回首页）
      inviteCode: '', // F-01：onLoad 传入的邀请码（邀请链接 ?invite=），仅验证码登录提交时透传给后端
      // 验证码登录表单
      smsPhone: '',
      smsCode: '',
      codeSending: false,
      smsCountdown: 0,
      smsTimer: null,
      smsLogging: false,
      // 密码登录表单
      pwdPhone: '',
      pwdPassword: '',
      pwdLogging: false,
      // C20：本次登录是否成功（成功路径不清 openCheckout；取消/返回时在 onUnload 清掉标志）。
      // 下划线开头在 Vue2 里不会被代理成响应式，无需参与渲染
      _loginOk: false,
      devHint: process.env.NODE_ENV !== 'production' // P11-48：开发环境验证码提示仅非生产环境展示
    }
  },
  onLoad(options) {
    // redirect 为 encodeURIComponent 后的目标页面路径（如 %2Fpages%2Findex%2Findex），原串保存、跳转时解码
    if (options && typeof options.redirect === 'string' && options.redirect) {
      this.redirect = options.redirect
    }
    // F-01：邀请链接进入时读取邀请码展示横幅；后端契约 8 位去混淆码，trim 后截断 16 位防脏参数（无效码由后端登录时忽略不绑定）
    if (options && typeof options.invite === 'string' && options.invite.trim()) {
      this.inviteCode = options.invite.trim().slice(0, 16)
    }
    // 登录态早已存在、又是被「去登录」带着 redirect 进来的：目标页就是他要回去的地方，
    // 停在登录页只会被读成"刚才那下没生效"→ 直接回跳。
    // 不带 redirect 的情况仍停留：他本来就是来登录的，跳走反而把登录这一步丢了。
    const user = this.$store.state.user
    if (this.redirect && user && user.token) this.goAfterLogin()
  },
  onUnload() {
    // 登录验证码倒计时定时器清理（对照首页 onUnload 对内嵌登录区块的处理）
    this.stopSmsCountdown()
    // C20：未登录成功就离开登录页（取消/直接返回）→ 清掉跳登录前写的 openCheckout 标志，不留残念；
    // 登录成功路径 _loginOk 已置 true，标志留给首页 onShow 消费并自清
    if (!this._loginOk) {
      try { uni.removeStorageSync('openCheckout') } catch (e) {}
    }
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
    // 页面级滚轮兜底：index.html 锁 html,body overflow:hidden 后 PC 滚轮默认滚动失效，手动接管页面滚动（照搜索页同款方案）
    this._pageWheelHandler = (e) => this.onPageWheel(e)
    document.addEventListener('wheel', this._pageWheelHandler, { passive: false })
  },
  // #endif
  methods: {
    // C11 返回：有页面栈回上一页；深链直达无栈（getCurrentPages 仅 1 层）reLaunch 回首页
    onBack() {
      const pages = typeof getCurrentPages === 'function' ? getCurrentPages() : []
      if (pages.length > 1) uni.navigateBack()
      else uni.reLaunch({ url: '/pages/index/index' })
    },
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
        this.startSmsCountdown()
      } catch (e) {
        // F-123：日上限 429（reason=sms_send_daily_limit）换人话；其余照旧透后端 message
        if (e && e.code === 429 && e.data && e.data.reason === 'sms_send_daily_limit') {
          this.showToast('今日发送次数已达上限，明日再试')
        } else {
          this.showToast((e && e.message) || '网络异常')
        }
      } finally {
        this.codeSending = false
      }
    },
    // 60s 倒计时：期间"获取验证码"置灰防重
    startSmsCountdown() {
      this.stopSmsCountdown()
      this.smsCountdown = 60
      this.smsTimer = setInterval(() => {
        this.smsCountdown--
        if (this.smsCountdown <= 0) this.stopSmsCountdown()
      }, 1000)
    },
    stopSmsCountdown() {
      if (this.smsTimer) { clearInterval(this.smsTimer); this.smsTimer = null }
      this.smsCountdown = 0
    },
    // 验证码登录：POST /api/auth/login（F-01/F-05 新号注册时随请求透传 inviteCode 绑定邀请关系
    // 并冻结邀请人现金，新人券不再自动发放、由新人在领券中心领取；老用户携带无效邀请码由后端忽略，前端不区分）。
    // 登录成功后一律按 redirect 规则跳转。
    async loginBySms() {
      if (this.smsLogging) return
      const phone = (this.smsPhone || '').trim()
      if (!/^1[3-9]\d{9}$/.test(phone)) { this.showToast('请输入正确的手机号'); return }
      const code = (this.smsCode || '').trim()
      if (!code) { this.showToast('请输入验证码'); return }
      this.smsLogging = true
      try {
        const res = await login(phone, code, this.inviteCode || '')
        const data = (res && res.data) || {}
        this.$store.commit('setUser', {
          token: data.token || '',
          id: data.user && data.user.id != null ? data.user.id : null,
          phone: (data.user && data.user.phone) || phone,
          // R8 头像链路补全（轮1 找茬）：后端登录响应已回传 data.user.avatar，此前丢弃导致
          // 登录后「我的」页头像回落默认 SVG，须透传入 store（setUser {...DEFAULT_USER,...payload} 保底）
          avatar: (data.user && data.user.avatar) || null
        })
        this.smsLogging = false
        // 登录成功后一律直接跳转（用户 2026-10-18 定：不要弹去留询问）。
        uni.showToast({ title: '登录成功', icon: 'success' })
        this._loginOk = true
        this.goAfterLogin()
      } catch (e) {
        this.smsLogging = false
        this.showToast((e && e.message) || '网络异常')
      }
    },
    // ==================== 密码登录 ====================
    // 密码登录：POST /api/auth/login-password；密码错误/未设密码（"请先使用验证码登录"）由后端 code:400 message 透出
    async loginWithPassword() {
      if (this.pwdLogging) return
      const phone = (this.pwdPhone || '').trim()
      if (!/^1[3-9]\d{9}$/.test(phone)) { this.showToast('请输入正确的手机号'); return }
      const password = this.pwdPassword || ''
      if (password.length < 6 || password.length > 20) { this.showToast('请输入6-20位密码'); return }
      this.pwdLogging = true
      try {
        const res = await loginByPassword(phone, password)
        const data = (res && res.data) || {}
        this.$store.commit('setUser', {
          token: data.token || '',
          id: data.user && data.user.id != null ? data.user.id : null,
          phone: (data.user && data.user.phone) || phone,
          // R8 头像链路补全（轮1 找茬）：同验证码登录口径，透传后端已回传的 data.user.avatar
          avatar: (data.user && data.user.avatar) || null
        })
        this.pwdLogging = false
        // 密码登录成功即已设密码：直接按 redirect 规则跳转
        uni.showToast({ title: '登录成功', icon: 'success' })
        this._loginOk = true
        this.goAfterLogin()
      } catch (e) {
        this.pwdLogging = false
        this.showToast((e && e.message) || '网络异常')
      }
    },
    // ==================== 登录后跳转（全站约定） ====================
    // 带 redirect 参数则解码回跳（须为 / 开头的页面路径，防脏参数跳坏），否则 reLaunch 回首页
    goAfterLogin() {
      // C20 续走结算：跳登录前写的 openCheckout=1 存在时一律回首页（首页 onShow 消费标志并自清，这里不清）
      if (uni.getStorageSync('openCheckout') === '1') {
        uni.reLaunch({ url: '/pages/index/index' })
        return
      }
      let target = '/pages/index/index'
      if (this.redirect) {
        try {
          const decoded = decodeURIComponent(this.redirect)
          if (decoded && decoded.charAt(0) === '/') target = decoded
        } catch (e) {
          // redirect 非法编码（半截百分号等）时保持回首页兜底
        }
      }
      uni.reLaunch({ url: target })
    },
    // ==================== H5 页面滚轮兜底 ====================
    // #ifdef H5
    // 页面级滚轮兜底：手动驱动 body 滚动（照搜索页同款方案）；本页无弹层，无需弹层放行守卫
    onPageWheel(e) {
      e.preventDefault()
      document.body.scrollTop += e.deltaY
    }
    // #endif
  }
}
</script>

<style scoped>
/* P11-48 三端登录页重设计（C 端）：深红渐变门厅 + var(--c-card) 表单区 + 主色 var(--c-primary) */
.login-page {
  position: relative;
  min-height: 100vh;
  background-color: var(--c-bg);
  box-sizing: border-box;
  padding: 0 0 60rpx;
}

/* ==================== 1. 品牌门厅（P11-48 §1-①） ==================== */
/* P11-48 验收修订：门厅 560rpx 是圆环「配送路线」插画与标题文字不相交的下限（400rpx 时大环压字），改前实测间隙为负 */
.hero {
  position: relative;
  overflow: hidden;
  height: 560rpx;
  padding: 88rpx 40rpx 0;
  padding-top: calc(var(--status-bar-height) + 24rpx);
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
}
/* C11 返回控件：custom 导航下自绘；P11-48 改为 64rpx 圆形玻璃钮，位于品牌行左侧 24rpx */
.login-back {
  width: 64rpx;
  height: 64rpx;
  margin-right: 24rpx;
  flex-shrink: 0;
  display: flex;
  align-items: center;
  justify-content: center;
  border-radius: 50%;
  background-color: rgba(255, 255, 255, 0.12);
  border: 1rpx solid rgba(255, 255, 255, 0.28);
  box-sizing: border-box;
}
.login-back-icon {
  font-size: 44rpx;
  color: #FFFFFF;
  line-height: 1;
  margin-top: -4rpx;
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

/* 线稿插画「配送路线」：同心圆环 + 门店标记 + 虚线斜向路线 + 流动小点 + 终点标记（P11-48） */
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

/* ==================== 0. 邀请横幅（P11-48 暖色卡 + 白色半透明「礼」方块） ==================== */
.invite-banner {
  display: flex;
  align-items: center;
  margin: 0 0 32rpx;
  background: linear-gradient(90deg, var(--c-warn-bright), var(--c-warn));
  border-radius: 20rpx;
  padding: 24rpx;
}
.invite-banner-icon {
  flex-shrink: 0;
  width: 56rpx;
  height: 56rpx;
  margin-right: 20rpx;
  border-radius: 14rpx;
  background-color: rgba(255, 255, 255, 0.22);
  display: flex;
  align-items: center;
  justify-content: center;
}
.invite-banner-icon-text {
  font-size: 28rpx;
  font-weight: 700;
  color: #FFFFFF;
  line-height: 1;
}
.invite-banner-texts {
  flex: 1;
  min-width: 0;
  display: flex;
  flex-direction: column;
}
.invite-banner-title {
  font-size: 28rpx;
  font-weight: 700;
  color: #FFFFFF;
  line-height: 1.3;
}
.invite-banner-sub {
  margin-top: 8rpx;
  font-size: 22rpx;
  color: rgba(255, 255, 255, 0.92);
  line-height: 1.3;
}

/* ==================== 2. 分段页签（P11-48） ==================== */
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

/* ==================== 3/4. 登录表单（P11-48：标签在上 + 方圆角输入框） ==================== */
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
/* 密码 tab 首行提示及验证码 tab 说明位于登录按钮下方，与上方拉开间距 */
.form-hint-loose {
  margin-top: 24rpx;
}
/* uni-button 默认圆角与 line-height 必须显式覆盖（本项目前科坑） */
.btn-main {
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
/* 提交飞行中禁用态：置灰提示"登录中…"，防重复提交（对照首页 .btn-confirm-disabled） */
.btn-main.btn-main-disabled {
  background-color: var(--c-primary-disabled);
  color: #FFFFFF;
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

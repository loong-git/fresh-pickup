<template>
  <view class="page">
    <view class="brand-block">
      <image class="logo-mark" :src="riderLogo" mode="aspectFit" />
      <view>
        <text class="brand">快兔配送</text>
        <text class="subtitle">骑手配送工作台</text>
      </view>
    </view>

    <view class="login-panel">
      <text class="panel-title">骑手登录</text>
      <text class="panel-copy">手机号注册需通过短信验证，提交后由运营审核；审核通过后即可登录接单。</text>

      <!-- #ifdef MP-WEIXIN -->
      <button
        class="wechat-button"
        open-type="getPhoneNumber"
        :disabled="wxLoading || !consented"
        @getphonenumber="loginWithWechatPhone"
      >
        {{ wxLoading ? '正在登录…' : '微信手机号快捷登录' }}
      </button>
      <view class="divider"><view></view><text>或使用手机号登录</text><view></view></view>
      <!-- #endif -->

      <view class="login-tabs">
        <view class="login-tab" :class="{ active: loginMode === 'sms' }" @click="switchLoginMode('sms')">短信验证码</view>
        <view class="login-tab" :class="{ active: loginMode === 'password' }" @click="switchLoginMode('password')">账号密码</view>
        <view class="login-tab" :class="{ active: loginMode === 'register' }" @click="switchLoginMode('register')">手机号注册</view>
      </view>

      <view class="field">
        <text class="field-label">手机号</text>
        <view class="phone-input-row">
          <text class="country-code">+86</text>
          <input
            class="input phone-input"
            v-model="phone"
            type="number"
            maxlength="11"
            placeholder="请输入骑手手机号"
            :disabled="loading"
          />
        </view>
      </view>

      <view v-if="loginMode !== 'password'" class="field">
        <text class="field-label">短信验证码</text>
        <view class="code-row">
          <input
            class="input code-input"
            v-model="code"
            type="number"
            maxlength="6"
            placeholder="请输入6位验证码"
            :disabled="loading"
          />
          <button class="send-button" :disabled="sending || countdownActive || !phoneValid" @click="send">
            {{ countdownActive ? `${countdown}s 后重发` : (sending ? '发送中…' : '获取验证码') }}
          </button>
        </view>
      </view>

      <view v-if="loginMode === 'register'" class="field">
        <text class="field-label">设置登录密码</text>
        <input
          class="input password-input"
          v-model="password"
          password
          maxlength="20"
          placeholder="请设置6-20位密码"
          :disabled="loading"
        />
      </view>

      <view v-else-if="loginMode === 'password'" class="field">
        <text class="field-label">登录密码</text>
        <input
          class="input password-input"
          v-model="password"
          password
          maxlength="20"
          placeholder="请输入6-20位密码"
          :disabled="loading"
        />
      </view>

      <view v-if="notice" class="notice" :class="noticeType">
        <text>{{ notice }}</text>
      </view>

      <view
        class="consent-row"
        role="checkbox"
        :aria-checked="String(consented)"
        :aria-label="consented ? '已同意用户服务协议和隐私保护政策' : '未同意用户服务协议和隐私保护政策'"
        @click="consented = !consented"
      >
        <view class="consent-check" :class="{ checked: consented }">{{ consented ? '✓' : '' }}</view>
        <view class="consent-copy">
          <text>我已阅读并同意</text>
          <text class="consent-link" @click.stop="openDocument('/pages/legal/terms')">《用户服务协议》</text>
          <text>和</text>
          <text class="consent-link" @click.stop="openDocument('/pages/legal/privacy')">《隐私保护政策》</text>
        </view>
      </view>

      <text v-if="!consented" class="consent-reminder">请阅读协议后自主勾选同意，系统不会默认代您同意</text>

      <button class="login-button" :disabled="loading || !canSubmit" @click="submit">
        {{ loading ? (loginMode === 'register' ? '正在提交…' : '正在验证…') : (loginMode === 'password' ? '账号密码登录' : loginMode === 'register' ? '提交注册并等待审核' : '登录骑手端') }}
      </button>
    </view>

    <view class="help-block">
      <text class="help-title">无法登录？</text>
      <text class="help-copy">新骑手可通过手机号注册，审核通过后登录接单。已有账号可直接登录；验证码5分钟内有效，请勿转发给他人。</text>
    </view>
    <view class="safe-bottom"></view>
  </view>
</template>

<script>
import { sendCode, login, loginPassword, registerRider, riderWechatLogin, TOKEN_KEY, RIDER_USER_KEY } from '@/api/index.js'
import riderLogo from '@/static/images/kuaintu-rider-logo.png'

export default {
  data: () => ({
    riderLogo,
    loginMode: 'sms',
    phone: '',
    code: '',
    password: '',
    countdown: 0,
    sending: false,
    loading: false,
    wxLoading: false,
    consented: false,
    timer: null,
    countdownPhone: '',
    notice: '',
    noticeType: 'info',
    registrationSubmitted: false
  }),
  computed: {
    phoneValid() {
      return /^1[3-9]\d{9}$/.test(this.phone)
    },
    formValid() {
      if (this.loginMode === 'password') {
        return this.phoneValid && this.password.length >= 6 && this.password.length <= 20
      }
      if (this.loginMode === 'register') {
        return this.phoneValid && /^\d{4,6}$/.test(this.code)
          && this.password.length >= 6 && this.password.length <= 20
          && !this.registrationSubmitted
      }
      return this.phoneValid && /^\d{4,6}$/.test(this.code)
    },
    countdownActive() {
      // 倒计时只绑定发码时的号码；切换到另一号码即可正常获取验证码。
      return this.countdown > 0 && this.countdownPhone === this.phone
    },
    canSubmit() {
      return this.formValid && this.consented
    }
  },
  watch: {
    phone() { this.registrationSubmitted = false },
    code() { this.registrationSubmitted = false },
    password() { this.registrationSubmitted = false }
  },
  onShow() {
    if (uni.getStorageSync(TOKEN_KEY)) uni.reLaunch({ url: '/pages/orders/orders' })
  },
  onUnload() {
    this.stopCountdown()
  },
  methods: {
    switchLoginMode(mode) {
      if (this.loading || !['sms', 'password', 'register'].includes(mode)) return
      this.loginMode = mode
      this.notice = ''
      this.noticeType = 'info'
    },
    openDocument(url) {
      uni.navigateTo({ url })
    },
    async wechatCode() {
      return new Promise((resolve, reject) => {
        uni.login({
          provider: 'weixin',
          success: result => result && result.code ? resolve(result.code) : reject(new Error('微信登录凭证获取失败')),
          fail: () => reject(new Error('微信登录凭证获取失败'))
        })
      })
    },
    async loginWithWechatPhone(event) {
      if (this.wxLoading || !this.consented) return
      const detail = event && event.detail
      if (!detail || !detail.code) {
        this.noticeType = 'error'
        this.notice = '需要授权手机号才能核验骑手账号。'
        return
      }
      this.wxLoading = true
      this.notice = ''
      try {
        const code = await this.wechatCode()
        const response = await riderWechatLogin(code, detail.code)
        this.completeLogin(response)
      } catch (error) {
        this.noticeType = 'error'
        this.notice = error.message || '微信快捷登录失败，请使用短信验证码登录。'
      } finally {
        this.wxLoading = false
      }
    },
    startCountdown(seconds = 60, phone = this.phone) {
      this.stopCountdown()
      this.countdownPhone = phone
      this.countdown = Math.max(1, Number(seconds) || 60)
      this.timer = setInterval(() => {
        this.countdown -= 1
        if (this.countdown <= 0) this.stopCountdown()
      }, 1000)
    },
    stopCountdown() {
      if (this.timer) clearInterval(this.timer)
      this.timer = null
      if (this.countdown < 0) this.countdown = 0
      if (this.countdown === 0) this.countdownPhone = ''
    },
    async send() {
      if (!this.phoneValid || this.sending || this.countdownActive) return
      if (!this.consented) {
        this.noticeType = 'error'
        this.notice = '请先阅读并同意服务协议和隐私保护政策。'
        return
      }
      this.sending = true
      this.notice = ''
      try {
        await sendCode(this.phone)
        this.noticeType = 'success'
        this.notice = '验证码已发送，请查看手机短信。'
        this.startCountdown(60, this.phone)
      } catch (error) {
        const retryAfter = error && error.data && Number(error.data.retryAfterSeconds)
        if (error && error.code === 429 && retryAfter) this.startCountdown(Math.min(retryAfter, 86400), this.phone)
        this.noticeType = 'error'
        this.notice = error.message || '验证码发送失败，请稍后重试。'
      } finally {
        this.sending = false
      }
    },
    async submit() {
      if (!this.canSubmit || this.loading) return
      this.loading = true
      this.notice = ''
      try {
        if (this.loginMode === 'register') {
          await registerRider(this.phone, this.code, this.password)
          this.registrationSubmitted = true
          this.noticeType = 'success'
          this.notice = '注册申请已提交，请等待运营审核通过后再登录。'
          return
        }
        const response = this.loginMode === 'password'
          ? await loginPassword(this.phone, this.password)
          : await login(this.phone, this.code)
        this.completeLogin(response)
      } catch (error) {
        this.noticeType = 'error'
        this.notice = error.message || '登录失败，请检查验证码后重试。'
      } finally {
        this.loading = false
      }
    },
    completeLogin(response) {
      const data = (response && response.data) || {}
      const user = data.user
      if (!user || user.role !== 'rider' || !data.token) {
        uni.removeStorageSync(TOKEN_KEY)
        uni.removeStorageSync(RIDER_USER_KEY)
        throw new Error('该手机号尚未开通骑手权限，请联系运营人员。')
      }
      uni.setStorageSync(TOKEN_KEY, data.token)
      const needsInitialProfile = !String(user.nickname || '').trim()
      const normalizedUser = {
        ...user,
        nickname: user.nickname || user.name || '',
        avatar: user.avatar || ''
      }
      uni.setStorageSync(RIDER_USER_KEY, normalizedUser)
      uni.reLaunch({ url: needsInitialProfile ? '/pages/profile/profile' : '/pages/orders/orders' })
    }
  }
}
</script>

<style scoped>
.page{min-height:100vh;padding:calc(92rpx + env(safe-area-inset-top)) 34rpx 0;background:#f3f5f6;box-sizing:border-box;color:#202426}
.brand-block{display:flex;align-items:center;gap:20rpx;margin:0 8rpx 50rpx}
.logo-mark{display:block;flex:0 0 104rpx;width:104rpx;height:104rpx}
.brand{display:block;font-size:42rpx;font-weight:750;line-height:1.2}.subtitle{display:block;margin-top:7rpx;color:#858c8f;font-size:22rpx}
.login-panel{padding:36rpx 30rpx 30rpx;border:1rpx solid #e4e8e9;border-radius:14rpx;background:#fff}
.panel-title{display:block;font-size:32rpx;font-weight:700}.panel-copy{display:block;margin:10rpx 0 32rpx;color:#7c8487;font-size:22rpx;line-height:1.6}
.wechat-button{width:100%;height:86rpx;margin:0;border-radius:9rpx;background:#168445;color:#fff;font-size:26rpx;font-weight:650;line-height:86rpx}.wechat-button::after{border:0}.wechat-button[disabled]{background:#94c2a7;color:#fff}
.divider{display:flex;align-items:center;gap:16rpx;margin:25rpx 0;color:#9aa0a2;font-size:19rpx}.divider view{flex:1;height:1rpx;background:#e6e9ea}
.login-tabs{display:grid;grid-template-columns:repeat(3,minmax(0,1fr));height:70rpx;margin:0 0 26rpx;padding:5rpx;border-radius:9rpx;background:#f1f3f3;box-sizing:border-box}.login-tab{display:flex;align-items:center;justify-content:center;border-radius:7rpx;color:#747c7f;font-size:21rpx;font-weight:600;white-space:nowrap}.login-tab.active{background:#fff;color:#c83232;box-shadow:0 2rpx 8rpx rgba(38,45,47,.08)}
.field{margin-bottom:24rpx}.field-label{display:block;margin:0 0 10rpx 2rpx;color:#4e5558;font-size:22rpx;font-weight:600}
.phone-input-row,.code-row{display:flex;align-items:center;gap:12rpx}.phone-input-row{height:86rpx;padding:0 18rpx;border:1rpx solid #dfe4e5;border-radius:9rpx;background:#fafbfb;box-sizing:border-box}
.country-code{padding-right:17rpx;border-right:1rpx solid #d9dddf;color:#50585a;font-size:25rpx}
.input{height:84rpx;box-sizing:border-box;color:#1f2426;font-size:27rpx}.phone-input{flex:1;padding-left:5rpx}.code-input{flex:1;min-width:0;padding:0 19rpx;border:1rpx solid #dfe4e5;border-radius:9rpx;background:#fafbfb}
.password-input{width:100%;padding:0 19rpx;border:1rpx solid #dfe4e5;border-radius:9rpx;background:#fafbfb}
.send-button{flex:0 0 210rpx;height:86rpx;margin:0;padding:0 10rpx;border:1rpx solid #ebcccc;border-radius:9rpx;background:#fff7f7;color:#c92f2f;font-size:22rpx;line-height:84rpx}
.send-button::after,.login-button::after{border:0}.send-button[disabled]{border-color:#e5e8e9;background:#f4f5f5;color:#a2a7a9}
.notice{margin:2rpx 0 22rpx;padding:15rpx 18rpx;border-radius:7rpx;font-size:21rpx;line-height:1.5}.notice.info{background:#eef3f7;color:#4d6373}.notice.success{background:#ebf6ef;color:#347151}.notice.error{background:#fff0ef;color:#b63a34}
.consent-row{display:flex;align-items:flex-start;gap:12rpx;margin:4rpx 0 8rpx}.consent-check{display:flex;align-items:center;justify-content:center;flex:0 0 30rpx;width:30rpx;height:30rpx;margin-top:1rpx;border:1rpx solid #bcc3c5;border-radius:5rpx;background:#fff;color:#fff;font-size:20rpx;line-height:1}.consent-check.checked{border-color:#d93636;background:#d93636}.consent-copy{flex:1;color:#838a8d;font-size:19rpx;line-height:1.55}.consent-link{color:#c83232}.consent-reminder{display:block;margin:0 0 20rpx 42rpx;color:#b05b22;font-size:19rpx;line-height:1.45}
.login-button{width:100%;height:88rpx;margin:8rpx 0 0;border-radius:9rpx;background:#d93636;color:#fff;font-size:27rpx;font-weight:650;line-height:88rpx}.login-button[disabled]{background:#e5a2a2;color:#fff}
.help-block{margin:28rpx 8rpx 0;padding:25rpx 22rpx;border-left:5rpx solid #cbd1d3;background:#e9edee}.help-title{display:block;font-size:23rpx;font-weight:650}.help-copy{display:block;margin-top:8rpx;color:#6f777a;font-size:21rpx;line-height:1.6}
.safe-bottom{height:calc(36rpx + env(safe-area-inset-bottom))}
</style>

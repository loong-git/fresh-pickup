<template>
  <div class="login-wrap">
    <!-- P12-3 左：品牌门厅（两档主题同为深色门厅，与运营端登录页同一套设计语言） -->
    <section class="brand-panel">
      <div class="brand-row enter">
        <div class="brand-mark" aria-hidden="true">鲜</div>
        <span class="brand-name">生鲜商家端</span><span class="brand-fresh">·鲜</span>
        <span class="brand-capsule">商家端</span>
      </div>

      <div class="brand-copy enter">
        <p class="brand-eyebrow">商家工作台</p>
        <p class="brand-title"><span>上货、接单、发货，</span><span>一台电脑就搞定。</span></p>
        <p class="brand-desc">生鲜配送商家后台。商品、备货、订单、结算，在同一个工作台里。</p>
      </div>

      <!-- 线稿插画「配送路线」：纯装饰 -->
      <svg class="brand-art" viewBox="0 0 640 560" width="640" height="560" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linejoin="round" aria-hidden="true" focusable="false">
        <circle class="art-ring art-ring--1" cx="168" cy="392" r="44"></circle>
        <circle class="art-ring art-ring--2" cx="168" cy="392" r="96"></circle>
        <circle cx="168" cy="392" r="150" opacity="0.24"></circle>
        <circle cx="168" cy="392" r="208" opacity="0.12"></circle>
        <path class="art-route" d="M168 392 C250 392 250 210 352 210 S470 150 520 128" stroke-dasharray="2 9" stroke-linecap="round" opacity="0.85"></path>
        <rect x="154" y="378" width="28" height="28" rx="8" stroke-width="2"></rect>
        <circle cx="168" cy="392" r="3" fill="currentColor" stroke="none"></circle>
        <circle cx="520" cy="128" r="20"></circle>
        <circle cx="520" cy="128" r="5" fill="currentColor" stroke="none"></circle>
      </svg>
    </section>

    <!-- P12-3 右：表单面板（随主题） -->
    <section class="form-panel">
      <!-- 右上角主题切换钮：写档 + 挂 html.dark 走 window.__setMerchantWebTheme -->
      <div class="login-theme-slot enter">
        <button
          type="button"
          class="login-theme-toggle"
          :title="webTheme === 'dark' ? '切换到浅色主题' : '切换到深色主题'"
          :aria-label="webTheme === 'dark' ? '切换到浅色主题' : '切换到深色主题'"
          @click="toggleWebTheme"
        >
          <svg v-if="webTheme === 'light'" viewBox="0 0 24 24" width="16" height="16" stroke="currentColor" stroke-width="2" fill="none" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">
            <path d="M21 12.79A9 9 0 1 1 11.21 3 7 7 0 0 0 21 12.79z"></path>
          </svg>
          <svg v-else viewBox="0 0 24 24" width="16" height="16" stroke="currentColor" stroke-width="2" fill="none" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">
            <circle cx="12" cy="12" r="5"></circle>
            <line x1="12" y1="1" x2="12" y2="3"></line>
            <line x1="12" y1="21" x2="12" y2="23"></line>
            <line x1="4.22" y1="4.22" x2="5.64" y2="5.64"></line>
            <line x1="18.36" y1="18.36" x2="19.78" y2="19.78"></line>
            <line x1="1" y1="12" x2="3" y2="12"></line>
            <line x1="21" y1="12" x2="23" y2="12"></line>
            <line x1="4.22" y1="19.78" x2="5.64" y2="18.36"></line>
            <line x1="18.36" y1="5.64" x2="19.78" y2="4.22"></line>
          </svg>
        </button>
      </div>

      <div class="form-body">
        <div class="form-col">
          <!-- 「访问受限」引导态：登录成功但 me 403 / 非商家角色 -->
          <template v-if="viewState === 'forbidden'">
            <header class="form-head enter">
              <h1 class="form-title">访问受限</h1>
              <p class="form-desc">{{ forbiddenGuideText }}</p>
            </header>
            <div class="result-alert" role="alert">
              <svg class="result-ico" viewBox="0 0 24 24" width="16" height="16" stroke="currentColor" stroke-width="2" fill="none" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">
                <circle cx="12" cy="12" r="10"></circle>
                <line x1="12" y1="8" x2="12" y2="12"></line>
                <line x1="12" y1="16" x2="12.01" y2="16"></line>
              </svg>
              <span>{{ forbiddenMessage || '无权限访问' }}</span>
            </div>
            <el-button class="login-submit" type="primary" :loading="checking" @click="onRecheck">重新检查</el-button>
            <el-button class="login-switch" @click="switchAccount">换个账号</el-button>
          </template>

          <template v-else>
            <header class="form-head enter">
              <h1 class="form-title">登录商家端</h1>
              <p class="form-desc">使用平台开通的商家手机号登录。未开通商家资质的账号暂不能进入工作台。</p>
            </header>

            <div class="form-main enter">
              <!-- 双页签：验证码登录 / 密码登录 -->
              <div class="seg" role="tablist">
                <button type="button" class="seg-item" :class="{ 'seg-item-active': activeTab === 'sms' }" role="tab" :aria-selected="activeTab === 'sms'" @click="switchTab('sms')">验证码登录</button>
                <button type="button" class="seg-item" :class="{ 'seg-item-active': activeTab === 'password' }" role="tab" :aria-selected="activeTab === 'password'" @click="switchTab('password')">密码登录</button>
              </div>

              <!-- 验证码登录 -->
              <el-form v-if="activeTab === 'sms'" class="login-form" @submit.prevent="onSmsSubmit">
                <div class="login-field">
                  <label class="field-label" for="sms-phone">手机号</label>
                  <el-input
                    id="sms-phone"
                    ref="smsPhoneInput"
                    v-model="smsPhone"
                    class="field-input"
                    maxlength="11"
                    placeholder="请输入手机号码"
                    autocomplete="tel"
                    :disabled="viewState === 'loading'"
                  >
                    <template #prefix>
                      <svg class="field-ico" viewBox="0 0 24 24" width="18" height="18" stroke="currentColor" stroke-width="2" fill="none" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">
                        <rect x="5" y="2" width="14" height="20" rx="2" ry="2"></rect>
                        <line x1="12" y1="18" x2="12.01" y2="18"></line>
                      </svg>
                    </template>
                  </el-input>
                  <p v-if="smsPhoneHint" class="field-hint" role="alert">{{ smsPhoneHint }}</p>
                </div>

                <div class="login-field">
                  <label class="field-label" for="sms-code">验证码</label>
                  <div class="code-row">
                    <el-input
                      id="sms-code"
                      ref="smsCodeInput"
                      v-model="smsCode"
                      class="field-input"
                      maxlength="6"
                      placeholder="请输入验证码"
                      autocomplete="one-time-code"
                      :disabled="viewState === 'loading'"
                    >
                      <template #prefix>
                        <svg class="field-ico" viewBox="0 0 24 24" width="18" height="18" stroke="currentColor" stroke-width="2" fill="none" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">
                          <rect x="3" y="11" width="18" height="11" rx="2" ry="2"></rect>
                          <path d="M7 11V7a5 5 0 0 1 10 0v4"></path>
                        </svg>
                      </template>
                    </el-input>
                    <el-button class="send-code-btn" :loading="codeSending" :disabled="viewState === 'loading' || codeSending || smsCountdown > 0" @click="onSendCode">
                      {{ codeSending ? '发送中…' : (smsCountdown > 0 ? resendText : '获取验证码') }}
                    </el-button>
                  </div>
                  <p v-if="smsCodeHint" class="field-hint" role="alert">{{ smsCodeHint }}</p>
                </div>

                <p v-if="isDev" class="dev-hint">开发环境验证码固定为 123456</p>

                <el-button class="login-submit" type="primary" native-type="submit" :loading="viewState === 'loading'" :disabled="locked">
                  {{ viewState === 'loading' ? '登录中…' : '登录' }}
                </el-button>
                <p class="form-note">未注册手机号验证通过后将自动注册（注册后仍需平台开通商家资质才能进工作台）</p>
              </el-form>

              <!-- 密码登录 -->
              <el-form v-else class="login-form" @submit.prevent="onPwdSubmit">
                <div class="login-field">
                  <label class="field-label" for="pwd-phone">手机号</label>
                  <el-input
                    id="pwd-phone"
                    ref="pwdPhoneInput"
                    v-model="pwdPhone"
                    class="field-input"
                    maxlength="11"
                    placeholder="请输入手机号码"
                    autocomplete="tel"
                    :disabled="viewState === 'loading'"
                  >
                    <template #prefix>
                      <svg class="field-ico" viewBox="0 0 24 24" width="18" height="18" stroke="currentColor" stroke-width="2" fill="none" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">
                        <rect x="5" y="2" width="14" height="20" rx="2" ry="2"></rect>
                        <line x1="12" y1="18" x2="12.01" y2="18"></line>
                      </svg>
                    </template>
                  </el-input>
                  <p v-if="pwdPhoneHint" class="field-hint" role="alert">{{ pwdPhoneHint }}</p>
                </div>

                <div class="login-field">
                  <label class="field-label" for="pwd-password">密码</label>
                  <el-input
                    id="pwd-password"
                    ref="pwdPasswordInput"
                    v-model="pwdPassword"
                    class="field-input"
                    type="password"
                    show-password
                    maxlength="20"
                    placeholder="请输入密码"
                    autocomplete="current-password"
                    :disabled="viewState === 'loading'"
                  >
                    <template #prefix>
                      <svg class="field-ico" viewBox="0 0 24 24" width="18" height="18" stroke="currentColor" stroke-width="2" fill="none" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">
                        <rect x="3" y="11" width="18" height="11" rx="2" ry="2"></rect>
                        <path d="M7 11V7a5 5 0 0 1 10 0v4"></path>
                      </svg>
                    </template>
                  </el-input>
                  <p v-if="pwdPasswordHint" class="field-hint" role="alert">{{ pwdPasswordHint }}</p>
                </div>

                <el-button class="login-submit" type="primary" native-type="submit" :loading="viewState === 'loading'" :disabled="locked">
                  {{ viewState === 'loading' ? '登录中…' : '登录' }}
                </el-button>
                <p class="form-note">未设置过密码的账号请用验证码登录</p>
              </el-form>

              <!-- 失败提示：只用后端 message 原文 -->
              <div v-if="viewState === 'error'" class="result-alert" role="alert">
                <svg class="result-ico" viewBox="0 0 24 24" width="16" height="16" stroke="currentColor" stroke-width="2" fill="none" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">
                  <circle cx="12" cy="12" r="10"></circle>
                  <line x1="12" y1="8" x2="12" y2="12"></line>
                  <line x1="12" y1="16" x2="12.01" y2="16"></line>
                </svg>
                <span>{{ errorText }}</span>
              </div>
              <p v-if="locked" class="result-lock">
                <svg class="result-ico" viewBox="0 0 24 24" width="14" height="14" stroke="currentColor" stroke-width="2" fill="none" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">
                  <circle cx="12" cy="12" r="10"></circle>
                  <polyline points="12 6 12 12 16 14"></polyline>
                </svg>
                <span>请 {{ waitDurationText(lockRemaining) }}后再试</span>
              </p>
            </div>
          </template>
        </div>
      </div>

      <footer class="form-foot">
        <span>生鲜配送 · 商家端</span>
        <span>仅限平台商家使用</span>
      </footer>
    </section>
  </div>
</template>

<script setup>
// P12-3 商家网页版登录页：分屏版式（左品牌门厅 / 右表单面板），验证码 + 密码双页签
// 登录成功 → setStoredToken → getMerchantMe 判 role==='merchant' → 进 /workspace
// 失败文案只用后端 message；403 兼容 data 为 null 形态
import { computed, onMounted, onUnmounted, ref, watch } from 'vue'
import { useRouter } from 'vue-router'
import { getMerchantMe, login, loginPassword, sendCode, setStoredToken, clearStoredToken, waitDurationText } from '../api'

const router = useRouter()

const isDev = import.meta.env.DEV

const activeTab = ref('sms')
const viewState = ref('ready') // 'ready' | 'loading' | 'forbidden' | 'error'
const errorText = ref('')
const forbiddenMessage = ref('')
const forbiddenReason = ref('')
const checking = ref(false)

// 表单字段
const smsPhone = ref('')
const smsCode = ref('')
const pwdPhone = ref('')
const pwdPassword = ref('')
const smsPhoneInput = ref(null)
const smsCodeInput = ref(null)
const pwdPhoneInput = ref(null)
const pwdPasswordInput = ref(null)

// 字段级行内提示
const smsPhoneHint = ref('')
const smsCodeHint = ref('')
const pwdPhoneHint = ref('')
const pwdPasswordHint = ref('')

watch(smsPhone, (v) => {
  if (String(v || '').trim() !== '') smsPhoneHint.value = ''
  // 换手机号收回上一个号码的发码倒计时
  if (smsCooldownPhone && String(v || '').trim() !== smsCooldownPhone) stopSmsCountdown()
})
watch(smsCode, (v) => {
  if (String(v || '').trim() !== '') smsCodeHint.value = ''
})
watch(pwdPhone, (v) => {
  if (String(v || '').trim() !== '') pwdPhoneHint.value = ''
})
watch(pwdPassword, (v) => {
  if (String(v || '').trim() !== '') pwdPasswordHint.value = ''
})

// —— 发码倒计时（发码成功 60s 起表；429 用后端 retryAfterSeconds 校正）——
const codeSending = ref(false)
const smsCountdown = ref(0)
let smsTimer = null
let smsCooldownPhone = ''
const resendText = computed(() => smsCountdown.value + 's 后重发')

function stopSmsCountdown() {
  if (smsTimer !== null) {
    clearInterval(smsTimer)
    smsTimer = null
  }
  smsCountdown.value = 0
  smsCooldownPhone = ''
}

function startSmsCountdown(seconds) {
  stopSmsCountdown()
  const n = Number(seconds)
  smsCountdown.value = Number.isFinite(n) && n > 0 ? Math.ceil(n) : 60
  smsTimer = setInterval(() => {
    smsCountdown.value -= 1
    if (smsCountdown.value <= 0) {
      smsCountdown.value = 0
      if (smsTimer !== null) {
        clearInterval(smsTimer)
        smsTimer = null
      }
    }
  }, 1000)
}

// —— 登录锁倒计时（429 / 401 带 retryAfterSeconds 时起表）——
const lockRemaining = ref(0)
let lockTimer = null
const locked = computed(() => lockRemaining.value > 0)

function stopLockCountdown() {
  if (lockTimer !== null) {
    clearInterval(lockTimer)
    lockTimer = null
  }
  lockRemaining.value = 0
}

function startLockCountdown(seconds) {
  stopLockCountdown()
  const n = Number(seconds)
  lockRemaining.value = Number.isFinite(n) && n > 0 ? Math.ceil(n) : 0
  if (lockRemaining.value <= 0) return
  lockTimer = setInterval(() => {
    lockRemaining.value -= 1
    if (lockRemaining.value <= 0) {
      lockRemaining.value = 0
      if (lockTimer !== null) {
        clearInterval(lockTimer)
        lockTimer = null
      }
    }
  }, 1000)
}

// 从错误载荷里读 retryAfterSeconds（不叫 retrySecondsOf，兼容 429 与锁定 401）
function retryAfterOf(error) {
  const n = Number(error && error.data && error.data.retryAfterSeconds)
  return Number.isFinite(n) && n > 0 ? n : 0
}

onUnmounted(() => {
  stopSmsCountdown()
  stopLockCountdown()
})

// —— 主题切换（独立键 merchant_web_theme）——
function readWebTheme() {
  try {
    return localStorage.getItem('merchant_web_theme') === 'dark' ? 'dark' : 'light'
  } catch (e) {
    return 'light'
  }
}
const webTheme = ref(readWebTheme())
const toggleWebTheme = () => {
  webTheme.value = window.__setMerchantWebTheme(webTheme.value === 'dark' ? 'light' : 'dark')
}
const syncWebTheme = () => {
  webTheme.value = readWebTheme()
}
onMounted(() => window.addEventListener('merchant-web-theme-change', syncWebTheme))
onUnmounted(() => window.removeEventListener('merchant-web-theme-change', syncWebTheme))

const PHONE_RE = /^1[3-9]\d{9}$/

function switchTab(tab) {
  if (viewState.value === 'loading') return
  activeTab.value = tab === 'password' ? 'password' : 'sms'
  viewState.value = 'ready'
  errorText.value = ''
}

// 发码：POST /api/auth/send-code；成功起 60s；429 用 retryAfterSeconds 校正；失败文案透后端 message
async function onSendCode() {
  if (codeSending.value || smsCountdown.value > 0 || viewState.value === 'loading') return
  const phone = String(smsPhone.value || '').trim()
  if (!PHONE_RE.test(phone)) {
    smsPhoneHint.value = phone ? '请输入正确的手机号' : '请输入手机号'
    if (smsPhoneInput.value) smsPhoneInput.value.focus()
    return
  }
  codeSending.value = true
  errorText.value = ''
  try {
    await sendCode(phone)
    viewState.value = 'ready'
    startSmsCountdown(60)
    smsCooldownPhone = phone
  } catch (e) {
    viewState.value = 'error'
    errorText.value = (e && e.message) || ''
    if (e && e.code === 429) {
      startSmsCountdown(retryAfterOf(e) || 60)
      smsCooldownPhone = phone
    }
  } finally {
    codeSending.value = false
  }
}

// 登录前校验：字段级行内提示
function validatePhoneCode() {
  const phone = String(smsPhone.value || '').trim()
  const code = String(smsCode.value || '').trim()
  smsPhoneHint.value = PHONE_RE.test(phone) ? '' : (phone ? '请输入正确的手机号' : '请输入手机号')
  smsCodeHint.value = code ? '' : '请输入验证码'
  if (smsPhoneHint.value) {
    if (smsPhoneInput.value) smsPhoneInput.value.focus()
    return false
  }
  if (smsCodeHint.value) {
    if (smsCodeInput.value) smsCodeInput.value.focus()
    return false
  }
  return true
}

function validatePhonePassword() {
  const phone = String(pwdPhone.value || '').trim()
  const password = String(pwdPassword.value || '')
  pwdPhoneHint.value = PHONE_RE.test(phone) ? '' : (phone ? '请输入正确的手机号' : '请输入手机号')
  pwdPasswordHint.value = password ? '' : '请输入密码'
  if (pwdPhoneHint.value) {
    if (pwdPhoneInput.value) pwdPhoneInput.value.focus()
    return false
  }
  if (pwdPasswordHint.value) {
    if (pwdPasswordInput.value) pwdPasswordInput.value.focus()
    return false
  }
  return true
}

async function onSmsSubmit() {
  if (locked.value || viewState.value === 'loading') return
  if (!validatePhoneCode()) return
  viewState.value = 'loading'
  errorText.value = ''
  try {
    const res = await login(String(smsPhone.value || '').trim(), String(smsCode.value || '').trim())
    const data = (res && res.data) || {}
    if (!data.token) {
      viewState.value = 'error'
      errorText.value = '登录返回异常，请重试'
      return
    }
    await afterToken(data.token)
  } catch (e) {
    handleLoginError(e)
  }
  // 登录中由 afterToken 的成功路径切走；失败分派已写 viewState
}

async function onPwdSubmit() {
  if (locked.value || viewState.value === 'loading') return
  if (!validatePhonePassword()) return
  viewState.value = 'loading'
  errorText.value = ''
  try {
    const res = await loginPassword(String(pwdPhone.value || '').trim(), String(pwdPassword.value || ''))
    const data = (res && res.data) || {}
    if (!data.token) {
      viewState.value = 'error'
      errorText.value = '登录返回异常，请重试'
      return
    }
    pwdPassword.value = ''
    await afterToken(data.token)
  } catch (e) {
    handleLoginError(e)
  }
}

function handleLoginError(e) {
  const err = e || {}
  if (err.code === 403) {
    viewState.value = 'forbidden'
    forbiddenMessage.value = (err.message || '').trim()
    forbiddenReason.value = (err.data && typeof err.data.reason === 'string') ? err.data.reason : ''
    return
  }
  viewState.value = 'error'
  errorText.value = err.message || ''
  const retryAfter = retryAfterOf(err)
  if (retryAfter > 0) {
    startLockCountdown(retryAfter)
  } else {
    stopLockCountdown()
  }
}

// 拿到 token 后判角色：role==='merchant' 才放行
async function afterToken(token) {
  setStoredToken(token)
  try {
    const res = await getMerchantMe()
    const me = (res && res.data) || {}
    if (me.role !== 'merchant') {
      showForbidden('账号已登录，但未绑定商家主体', '')
      return
    }
    viewState.value = 'ready'
    await router.push('/workspace')
  } catch (e) {
    const err = e || {}
    if (err.code === 403) {
      showForbidden(err.message || '', (err.data && typeof err.data.reason === 'string') ? err.data.reason : '')
      return
    }
    if (err.code === 401) {
      clearStoredToken()
      viewState.value = 'error'
      errorText.value = err.message || '登录状态已失效，请重新登录'
      return
    }
    viewState.value = 'error'
    errorText.value = err.message || ''
  }
}

function showForbidden(message, reason) {
  viewState.value = 'forbidden'
  forbiddenMessage.value = (typeof message === 'string' ? message : '').trim()
  forbiddenReason.value = reason || ''
}

const forbiddenGuideText = computed(() => {
  if (forbiddenReason.value === 'not_merchant') return '该账号未开通商家权限，工作台不对其开放。'
  if (forbiddenReason.value === 'user_banned') return '该账号已被封禁，工作台不对其开放。'
  return '当前账号可能没有商家权限（未开通 / 已停业 / 被限制），工作台不对其开放。'
})

// 403 后保留 token 供「重新检查」；换账号才清 token 与表单
async function onRecheck() {
  if (checking.value) return
  checking.value = true
  try {
    const res = await getMerchantMe()
    const me = (res && res.data) || {}
    if (me.role === 'merchant') {
      await router.push('/workspace')
      return
    }
    showForbidden('账号已登录，但未绑定商家主体', '')
  } catch (e) {
    const err = e || {}
    if (err.code === 403) {
      showForbidden(err.message || '', (err.data && typeof err.data.reason === 'string') ? err.data.reason : '')
    } else if (err.code === 401) {
      clearStoredToken()
      viewState.value = 'error'
      errorText.value = err.message || '登录状态已失效，请重新登录'
    } else {
      viewState.value = 'error'
      errorText.value = err.message || ''
    }
  } finally {
    checking.value = false
  }
}

function switchAccount() {
  clearStoredToken()
  stopSmsCountdown()
  stopLockCountdown()
  viewState.value = 'ready'
  errorText.value = ''
  forbiddenMessage.value = ''
  forbiddenReason.value = ''
  smsPhone.value = ''
  smsCode.value = ''
  pwdPhone.value = ''
  pwdPassword.value = ''
  smsPhoneHint.value = ''
  smsCodeHint.value = ''
  pwdPhoneHint.value = ''
  pwdPasswordHint.value = ''
  activeTab.value = 'sms'
}
</script>

<style scoped>
/* P12-3 商家网页版登录页：非对称分屏（左深色品牌门厅 / 右随主题表单面板） */
.login-wrap {
  display: grid;
  grid-template-columns: minmax(0, 1.15fr) minmax(440px, 0.85fr);
  min-height: 100vh;
  min-height: 100dvh;
  background: var(--mw-bg);
}

/* ===== 左：品牌门厅 ===== */
.brand-panel {
  position: relative;
  isolation: isolate;
  overflow: hidden;
  display: flex;
  flex-direction: column;
  justify-content: space-between;
  padding: 56px 64px;
  color: #FFFFFF;
  background: linear-gradient(150deg, var(--mw-login-grad-0) 0%, var(--mw-login-grad-1) 42%, var(--mw-login-grad-2) 100%);
  border-right: 1px solid rgba(255, 255, 255, 0.08);
}
.brand-panel::before {
  content: '';
  position: absolute;
  inset: 0;
  z-index: 0;
  background-image: radial-gradient(rgba(255, 255, 255, 0.12) 1px, transparent 1.2px);
  background-size: 24px 24px;
  -webkit-mask-image: linear-gradient(to left, rgba(0, 0, 0, 1), transparent 64%);
  mask-image: linear-gradient(to left, rgba(0, 0, 0, 1), transparent 64%);
  pointer-events: none;
}
.brand-row,
.brand-copy {
  position: relative;
  z-index: 1;
}
.brand-row {
  display: flex;
  align-items: center;
  gap: 10px;
}
.brand-mark {
  width: 40px;
  height: 40px;
  border-radius: 10px;
  background: var(--el-color-primary);
  color: #FFFFFF;
  font-size: 20px;
  font-weight: 700;
  display: flex;
  align-items: center;
  justify-content: center;
  flex-shrink: 0;
}
.brand-name {
  font-size: 15px;
  font-weight: 700;
  letter-spacing: 0.5px;
  white-space: nowrap;
  color: inherit;
}
.brand-fresh {
  font-size: 14px;
  font-weight: 800;
  color: var(--mw-login-accent);
  letter-spacing: 1px;
  white-space: nowrap;
}
.brand-capsule {
  margin-left: 4px;
  padding: 2px 10px;
  border: 1px solid rgba(255, 255, 255, 0.22);
  border-radius: 999px;
  background: rgba(255, 255, 255, 0.12);
  color: #FFFFFF;
  font-size: 12px;
  line-height: 18px;
  white-space: nowrap;
}
.brand-copy {
  max-width: 880px;
  margin: 32px 0;
}
.brand-eyebrow {
  display: flex;
  align-items: center;
  gap: 10px;
  margin: 0 0 14px;
  font-size: 12px;
  letter-spacing: 0.2em;
  color: rgba(255, 255, 255, 0.62);
}
.brand-eyebrow::before {
  content: '';
  width: 24px;
  height: 1px;
  flex-shrink: 0;
  background: currentColor;
}
.brand-title {
  margin: 0 0 14px;
  font-size: 40px;
  font-weight: 700;
  line-height: 1.25;
  letter-spacing: -0.01em;
}
.brand-title span {
  display: block;
  white-space: nowrap;
}
.brand-desc {
  margin: 0;
  font-size: 15px;
  line-height: 1.8;
  color: rgba(255, 255, 255, 0.72);
}
.brand-art {
  position: absolute;
  z-index: 0;
  right: -9px;
  bottom: -20px;
  width: 210px;
  height: auto;
  color: var(--mw-login-accent);
  opacity: 0.6;
  pointer-events: none;
}
@media (max-width: 1279.98px) {
  .brand-art {
    display: none;
  }
}
@media (min-width: 1440px) {
  .brand-art {
    width: 280px;
    right: -20px;
    bottom: -38px;
  }
}
@media (min-width: 1600px) {
  .brand-art {
    width: 360px;
    right: -32px;
    bottom: -60px;
  }
}

/* ===== 右：表单面板 ===== */
.form-panel {
  position: relative;
  display: flex;
  flex-direction: column;
  min-width: 0;
  padding: 48px 56px;
  background: var(--mw-bg);
}
.form-body {
  flex: 1;
  display: grid;
  place-items: center;
  padding-top: 40px;
}
.login-theme-slot {
  position: absolute;
  top: 48px;
  right: 56px;
  line-height: 0;
}
.login-theme-toggle {
  width: 36px;
  height: 36px;
  display: inline-flex;
  align-items: center;
  justify-content: center;
  padding: 0;
  border: 1px solid var(--el-border-color);
  border-radius: 10px;
  background: transparent;
  color: var(--el-text-color-regular);
  cursor: pointer;
}
.login-theme-toggle:hover {
  border-color: var(--el-border-color-hover);
  background: var(--el-fill-color-light);
  color: var(--el-text-color-primary);
}
.login-theme-toggle:focus-visible {
  outline: 2px solid var(--el-color-primary);
  outline-offset: 2px;
}
.login-theme-toggle:active {
  transform: translateY(1px);
}
.form-col {
  width: 100%;
  max-width: 384px;
}
.form-title {
  margin: 0 0 8px;
  font-size: 28px;
  font-weight: 700;
  line-height: 1.3;
  letter-spacing: -0.01em;
  color: var(--el-text-color-primary);
}
.form-desc {
  margin: 0;
  max-width: 30em;
  font-size: 14px;
  line-height: 1.75;
  color: var(--el-text-color-regular);
}
.form-head {
  margin-bottom: 20px;
}
.seg {
  display: grid;
  grid-template-columns: 1fr 1fr;
  gap: 4px;
  padding: 4px;
  margin-bottom: 20px;
  border-radius: 10px;
  background: var(--mw-card-soft);
  border: 1px solid var(--mw-border);
}
.seg-item {
  height: 36px;
  border: 0;
  border-radius: 8px;
  background: transparent;
  color: var(--el-text-color-secondary);
  font-size: 14px;
  font-weight: 600;
  cursor: pointer;
}
.seg-item-active {
  background: var(--mw-card);
  color: var(--el-color-primary);
  box-shadow: 0 1px 3px rgba(0, 0, 0, 0.12);
}
.login-field + .login-field {
  margin-top: 18px;
}
.field-label {
  display: block;
  margin-bottom: 8px;
  font-size: 14px;
  font-weight: 600;
  line-height: 1.5;
  color: var(--el-text-color-regular);
  cursor: pointer;
}
.field-input {
  width: 100%;
  --el-input-height: 44px;
  --el-input-border-radius: 10px;
}
.field-ico {
  display: block;
}
.field-hint {
  margin: 6px 0 0;
  font-size: 13px;
  line-height: 1.5;
  color: var(--el-color-danger);
}
.code-row {
  display: flex;
  gap: 8px;
  align-items: center;
}
.code-row .field-input {
  flex: 1;
  min-width: 0;
}
.send-code-btn {
  height: 44px;
  flex-shrink: 0;
  min-width: 104px;
}
.dev-hint {
  margin: 12px 0 0;
  font-size: 12px;
  line-height: 1.5;
  color: var(--el-color-success);
}
.login-submit {
  width: 100%;
  height: 44px;
  margin-top: 24px;
  font-size: 15px;
  font-weight: 600;
}
.login-switch {
  width: 100%;
  height: 40px;
  margin-top: 12px;
  margin-left: 0;
}
.form-note {
  margin: 14px 0 0;
  font-size: 12px;
  line-height: 1.7;
  color: var(--el-text-color-secondary);
}
.result-alert {
  display: flex;
  align-items: flex-start;
  gap: 8px;
  margin-top: 12px;
  padding: 10px 12px;
  border: 1px solid var(--mw-danger-border);
  border-radius: 10px;
  background: var(--mw-danger-bg);
  color: var(--mw-danger-text);
  font-size: 13px;
  line-height: 1.6;
  overflow-wrap: anywhere;
}
.result-lock {
  display: flex;
  align-items: center;
  gap: 6px;
  margin: 12px 0 0;
  font-size: 13px;
  line-height: 1.6;
  color: var(--mw-warn-text);
}
.result-alert + .result-lock {
  margin-top: 8px;
}
.result-ico {
  flex-shrink: 0;
}
.result-alert .result-ico {
  margin-top: 2px;
}
.form-foot {
  width: 100%;
  max-width: 384px;
  margin: 0 auto;
  display: flex;
  justify-content: space-between;
  gap: 12px;
  padding-top: 32px;
  font-size: 12px;
  line-height: 1.5;
  color: var(--el-text-color-secondary);
}

/* ===== 动效 ===== */
.enter {
  animation: enter-up 480ms cubic-bezier(0.16, 1, 0.3, 1) both;
}
.brand-row {
  animation-delay: 0ms;
}
.brand-copy {
  animation-delay: 80ms;
}
.form-head {
  animation-delay: 120ms;
}
.form-main {
  animation-delay: 200ms;
}
.login-theme-slot {
  animation-delay: 240ms;
}
@keyframes enter-up {
  from {
    opacity: 0;
    transform: translateY(12px);
  }
  to {
    opacity: 1;
    transform: translateY(0);
  }
}
@media (prefers-reduced-motion: reduce) {
  .enter {
    animation: none;
  }
}

/* ===== 响应式 ===== */
@media (max-width: 959.98px) {
  .login-wrap {
    grid-template-columns: minmax(0, 1fr);
    grid-template-rows: auto 1fr;
  }
  .brand-panel {
    padding: 28px 24px;
    border-right: 0;
    border-bottom: 1px solid rgba(255, 255, 255, 0.08);
  }
  .brand-eyebrow {
    display: none;
  }
  .brand-copy {
    margin: 20px 0 0;
  }
  .brand-title {
    font-size: 26px;
  }
}
@media (max-width: 479.98px) {
  .form-panel {
    padding: 32px 24px;
  }
  .login-theme-slot {
    top: 32px;
    right: 24px;
  }
}
</style>

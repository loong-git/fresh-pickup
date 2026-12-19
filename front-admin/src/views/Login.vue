<template>
  <div class="login-wrap">
    <!-- P11-47 §1 左：品牌面板（两档主题同为深色门厅）。品牌行 / 主文案 / 模块索引三段，
         右下角线稿插画与细点阵都压在文字层之下。 -->
    <section class="brand-panel">
      <div class="brand-row enter">
        <div class="brand-mark" aria-hidden="true">鲜</div>
        <span class="brand-name">生鲜运营端</span><span class="brand-fresh">·鲜</span>
        <span class="brand-capsule">运营端</span>
      </div>

      <div class="brand-copy enter">
        <p class="brand-eyebrow">运营工作台</p>
        <!-- 标题只在逗号处折行（两段各自不拆开），文案本身一字未动 -->
        <p class="brand-title"><span>货、单、券、账，</span><span>一处管完。</span></p>
        <p class="brand-desc">生鲜配送的运营后台。到货发车、订单履约、秒杀与券、账期结算，都在同一个工作台里。</p>
      </div>

      <!-- 模块索引：与壳侧栏 18 条入口一一对应，不得增、删、改名 -->
      <div class="brand-index enter">
        <p class="index-title">登录后可做的事</p>
        <ul class="index-list" role="list">
          <li class="index-row"><span class="index-group">看数</span><span class="index-items">大盘</span></li>
          <li class="index-row"><span class="index-group">交易与商品</span><span class="index-items">订单管理 · 商品管理 · 秒杀商品 · 券模板 · 免费领活动 · 搜索别名 · 字典管理</span></li>
          <li class="index-row"><span class="index-group">履约与资金</span><span class="index-items">自提点管理 · 到货发车 · 结算中心 · 主理人钱包</span></li>
          <li class="index-row"><span class="index-group">审核与风控</span><span class="index-items">审计记录 · 封禁管理 · 限流观测 · 评价审核 · 入驻审核 · 商家入驻</span></li>
        </ul>
      </div>

      <!-- 线稿插画「配送路线」：纯装饰，被面板裁切，不接指针事件 -->
      <svg class="brand-art" viewBox="0 0 640 560" width="640" height="560" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linejoin="round" aria-hidden="true" focusable="false">
        <!-- 同心圆环四枚：最内两枚带呼吸动效 -->
        <circle class="art-ring art-ring--1" cx="168" cy="392" r="44"></circle>
        <circle class="art-ring art-ring--2" cx="168" cy="392" r="96"></circle>
        <circle cx="168" cy="392" r="150" opacity="0.24"></circle>
        <circle cx="168" cy="392" r="208" opacity="0.12"></circle>
        <!-- 配送路线：门店 → 终点，虚线缓慢流动 -->
        <path class="art-route" d="M168 392 C250 392 250 210 352 210 S470 150 520 128" stroke-dasharray="2 9" stroke-linecap="round" opacity="0.85"></path>
        <!-- 门店标记 -->
        <rect x="154" y="378" width="28" height="28" rx="8" stroke-width="2"></rect>
        <circle cx="168" cy="392" r="3" fill="currentColor" stroke="none"></circle>
        <!-- 终点标记 -->
        <circle cx="520" cy="128" r="20"></circle>
        <circle cx="520" cy="128" r="5" fill="currentColor" stroke="none"></circle>
      </svg>
    </section>

    <!-- P11-47 §1 右：表单面板（随主题）。内容列在面板内水平、垂直居中，页脚贴面板底部、与内容列对齐。 -->
    <section class="form-panel">
      <!-- P11-47 D-4 登录页主题切换钮（纯 UI）：与壳顶栏切换钮同一入口 window.__setAdminTheme，图标显示的是点击后进入的档位。
           进场与定位放包裹层，按钮本体的按下位移才不会被进场动画的填充压住 -->
      <div class="login-theme-slot enter">
        <button
          type="button"
          class="login-theme-toggle"
          :title="adminTheme === 'dark' ? '切换到浅色主题' : '切换到深色主题'"
          :aria-label="adminTheme === 'dark' ? '切换到浅色主题' : '切换到深色主题'"
          @click="toggleAdminTheme"
        >
          <svg v-if="adminTheme === 'light'" viewBox="0 0 24 24" width="16" height="16" stroke="currentColor" stroke-width="2" fill="none" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">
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
          <header class="form-head enter">
            <h1 class="form-title">登录运营端</h1>
            <p class="form-desc">使用平台分配的运营账号。账号不开放自助注册，权限由平台管理员授予。</p>
          </header>

          <div class="form-main enter">
            <el-form class="login-form" @submit.prevent="onSubmit">
              <!-- 字段一：账号。label 与原生 input 以 id 关联；autofocus 是 P11-47 §4 改动③ -->
              <div class="login-field">
                <label class="field-label" for="login-account">账号</label>
                <el-input
                  id="login-account"
                  ref="accountInput"
                  v-model="username"
                  class="field-input"
                  placeholder="请输入运营账号"
                  autocomplete="username"
                  clearable
                  autofocus
                  :disabled="viewState === 'loading'"
                >
                  <template #prefix>
                    <svg class="field-ico" viewBox="0 0 24 24" width="18" height="18" stroke="currentColor" stroke-width="2" fill="none" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">
                      <path d="M20 21v-2a4 4 0 0 0-4-4H8a4 4 0 0 0-4 4v2"></path>
                      <circle cx="12" cy="7" r="4"></circle>
                    </svg>
                  </template>
                </el-input>
                <!-- 字段级行内提示（P11-47 §4 改动①）：默认不渲染；该字段一旦有输入即消失 -->
                <p v-if="accountHint" class="field-hint" role="alert">请输入账号</p>
              </div>

              <!-- 字段二：密码 -->
              <div class="login-field">
                <label class="field-label" for="login-password">密码</label>
                <el-input
                  id="login-password"
                  ref="passwordInput"
                  v-model="password"
                  class="field-input"
                  type="password"
                  show-password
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
                <p v-if="passwordHint" class="field-hint" role="alert">请输入密码</p>
              </div>

              <!-- loading 文案「登录中…」是 P11-47 §4 改动②；loading / disabled 绑定不变 -->
              <el-button
                class="login-submit"
                type="primary"
                native-type="submit"
                :loading="viewState === 'loading'"
                :disabled="locked"
              >
                {{ viewState === 'loading' ? '登录中…' : '登录' }}
              </el-button>
            </el-form>

            <!-- 失败文案只有后端 message 原文这一处来源：三种失败（账号不存在 / 口令错 / 已停用）在
                 服务端本来就是同一句「用户名或密码错误」（D-5 防枚举），页面不得自己分支、
                 不得推断成「锁定中」「账号不存在」这类可区分信号。
                 锁定态唯一的例外是后端在 data 里如实给的 retryAfterSeconds——那是既有载荷的转述，不是推断。
                 P11-47：这里只换了形态（软底提示条 + role=alert），文案的来源与取值一字不动。 -->
            <div v-if="viewState === 'error' || viewState === 'forbidden'" class="result-alert" role="alert">
              <svg class="result-ico" viewBox="0 0 24 24" width="16" height="16" stroke="currentColor" stroke-width="2" fill="none" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">
                <circle cx="12" cy="12" r="10"></circle>
                <line x1="12" y1="8" x2="12" y2="12"></line>
                <line x1="12" y1="16" x2="12.01" y2="16"></line>
              </svg>
              <span>{{ errorText }}</span>
            </div>
            <!-- 锁定倒计时一行：秒数只能经 waitDurationText 转述，不得裸插进模板，
                 也不得新增任何页面自己推断的锁定文案 -->
            <p v-if="locked" class="result-lock">
              <svg class="result-ico" viewBox="0 0 24 24" width="14" height="14" stroke="currentColor" stroke-width="2" fill="none" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">
                <circle cx="12" cy="12" r="10"></circle>
                <polyline points="12 6 12 12 16 14"></polyline>
              </svg>
              <span>请 {{ waitDurationText(lockRemaining) }}后再试</span>
            </p>
          </div>
        </div>
      </div>

      <footer class="form-foot">
        <span>生鲜配送 · 运营端</span>
        <span>仅限平台运营人员使用</span>
      </footer>
    </section>
  </div>
</template>

<script setup>
// 运营登录页（F-20.11 Step 4）：两字段 + 提交。
// 请求纪律由 src/api/index.js 收敛：本页面**不碰 fetch**、不碰 Authorization 头
// （adminLogin() 内部 loginRequest:true → 强制不带 Authorization）。
// viewState 单值互斥：'ready' | 'loading' | 'forbidden' | 'error'
// （登录页现状读数：后端只会给 200 / 401 / 429，403 走不到，分支保留是为与另两页同一套状态语义，
//  且真出现 403 时它不能被当登录失效处理——见 api 层 401/403 严格分流那条）。
// P11-47 登录页重设计只换模板与样式：下面的登录请求、状态机、口令即清、锁定倒计时逐行保留，
// script 段只按契约 §4 动三处——空表单吐司改字段级行内提示、按钮 loading 文案、账号框 autofocus。
// 另有 D-4 主题切换一块（纯 UI 读数，不参与登录状态机）。
import { computed, onMounted, onUnmounted, ref, watch } from 'vue'
import { useRouter } from 'vue-router'
import { adminLogin, setStoredToken, waitDurationText } from '../api'

const router = useRouter()

const viewState = ref('ready')
const username = ref('')
const password = ref('')
const errorText = ref('')

// P11-47 §4 改动①（纯展示状态，不参与登录判定）：字段级行内提示 + 两枚输入框的模板引用。
// 空表单提交时给缺失字段挂提示、把焦点移过去；对应字段一旦有非空白输入，提示即清——
// 盯的是 v-model 本身而不是 input 事件（浏览器自动填充不一定派发它），空判口径与提交时的 trim 一致。
const accountHint = ref(false)
const passwordHint = ref(false)
const accountInput = ref(null)
const passwordInput = ref(null)
const hasText = (value) => String(value == null ? '' : value).trim() !== ''
watch([username, password], ([name, pass]) => {
  if (hasText(name)) accountHint.value = false
  if (hasText(pass)) passwordHint.value = false
})

// 锁定倒计时：秒数只来自后端 data.retryAfterSeconds（AdminAuthServiceImpl 按 Caffeine 剩余 TTL 推算），
// 页面自己不猜锁定时长、不做「大概锁 10 分钟」这类推断。
const lockRemaining = ref(0)
let lockTimer = null
const locked = computed(() => lockRemaining.value > 0)

function stopLockCountdown() {
  if (lockTimer !== null) {
    clearInterval(lockTimer)
    lockTimer = null
  }
}

function startLockCountdown(seconds) {
  stopLockCountdown()
  lockRemaining.value = seconds
  lockTimer = setInterval(() => {
    lockRemaining.value -= 1
    if (lockRemaining.value <= 0) {
      // 归零自动解禁并收尾定时器（不留一个每秒钟空转的 interval）
      lockRemaining.value = 0
      stopLockCountdown()
    }
  }, 1000)
}

// 组件卸载（含登录成功跳走）必须清定时器：否则 interval 仍在改一个已经没人看的 ref，
// 且在 React/Vue 这类框架里都是典型的泄漏点
onUnmounted(() => {
  stopLockCountdown()
})

async function onSubmit() {
  if (locked.value || viewState.value === 'loading') return
  // P4-12 D4：空表单不发请求（白耗 5次/60s 的登录桶），也不改 viewState（保持 ready、不动锁定倒计时）。
  const nameText = String(username.value == null ? '' : username.value).trim()
  const passText = String(password.value == null ? '' : password.value).trim()
  if (!nameText || !passText) {
    // P11-47 §4 改动①：吐司换成字段级行内提示——缺哪个字段就在它下方点名，焦点落到第一个缺失字段。
    // 不变量与 P4-12 D4 相同：不发请求、不改 viewState、不动锁定倒计时。
    accountHint.value = !nameText
    passwordHint.value = !passText
    const firstMissing = nameText ? passwordInput.value : accountInput.value
    if (firstMissing) firstMissing.focus()
    return
  }
  viewState.value = 'loading'
  errorText.value = ''
  try {
    const envelope = await adminLogin(username.value, password.value)
    const data = envelope.data || {}
    if (!data.token) {
      // 200 但没有 token 是后端契约外的形状：按失败如实报，绝不「当成功推进去」
      viewState.value = 'error'
      errorText.value = '登录返回异常，请重试'
      return
    }
    setStoredToken(data.token)
    // 口令只在本次请求的 body 里，不落脚本变量以外的任何地方：成功即清掉输入
    password.value = ''
    await router.replace('/overview')
  } catch (err) {
    const e = err || {}
    if (e.code === 403) {
      viewState.value = 'forbidden'
    } else {
      viewState.value = 'error'
    }
    errorText.value = e.message || '登录失败，请重试'
    const retryAfter = e.data && Number(e.data.retryAfterSeconds)
    if (retryAfter > 0) {
      startLockCountdown(retryAfter)
    } else {
      stopLockCountdown()
      lockRemaining.value = 0
    }
  }
}

// —— P11-47 D-4 主题切换（纯 UI 状态，不参与登录状态机）——
// 读数口径与 main.js 挂载前那次一致；切换唯一入口仍是 window.__setAdminTheme（写档 + 挂 class），返回值回填读数。
// 读 storage 加 try/catch：隐私模式 / 存储被禁时按默认浅色档，页面照常可用（与壳层同纪律）。
function readAdminTheme() {
  try {
    return localStorage.getItem('admin_theme') === 'dark' ? 'dark' : 'light'
  } catch (e) {
    // 禁存储环境：默认浅色档
    return 'light'
  }
}
const adminTheme = ref(readAdminTheme())
const toggleAdminTheme = () => {
  adminTheme.value = window.__setAdminTheme(adminTheme.value === 'dark' ? 'light' : 'dark')
}
// 订阅切换广播：别处切了主题时本页读数同步回填
const syncAdminTheme = () => {
  adminTheme.value = readAdminTheme()
}
onMounted(() => window.addEventListener('admin-theme-change', syncAdminTheme))
onUnmounted(() => window.removeEventListener('admin-theme-change', syncAdminTheme))
</script>

<style scoped>
/* P11-47 运营登录页重设计（契约 §1~§3）：非对称分屏——左深蓝品牌面板 / 右随主题表单面板。
   只换皮：登录请求、状态机、锁定倒计时的逻辑一行不动（见 script 段）。
   .console-content 有固定 20px 内边距，负外边距把它抵消、让分屏拉满幅（沿用原登录页手法）；
   全高先写 100vh、再用 100dvh 覆盖，移动端地址栏收放时不多出一截。
   颜色一律 var(--…)（两档主题变量层在壳组件里，本页不新增变量），叠加层用 rgba。 */
.login-wrap {
  display: grid;
  grid-template-columns: minmax(0, 1.15fr) minmax(440px, 0.85fr);
  margin: -20px;
  min-height: 100vh;
  min-height: 100dvh;
}

/* ===== 左：品牌面板（两档主题同为深色门厅） ===== */
.brand-panel {
  position: relative;
  isolation: isolate;
  overflow: hidden;
  display: flex;
  flex-direction: column;
  justify-content: space-between;
  padding: 56px 64px;
  color: #fff;
  background: linear-gradient(150deg, var(--admin-login-grad-0) 0%, var(--admin-login-grad-1) 42%, var(--admin-login-grad-2) 100%);
  border-right: 1px solid rgba(255, 255, 255, 0.08);
}
/* 细点阵层：24px 网格的淡蓝圆点，遮罩做从右到左的渐隐 */
.brand-panel::before {
  content: '';
  position: absolute;
  inset: 0;
  z-index: 0;
  background-image: radial-gradient(rgba(157, 192, 251, 0.14) 1px, transparent 1.2px);
  background-size: 24px 24px;
  -webkit-mask-image: linear-gradient(to left, rgba(0, 0, 0, 1), transparent 64%);
  mask-image: linear-gradient(to left, rgba(0, 0, 0, 1), transparent 64%);
  pointer-events: none;
}
/* 三段文字压在点阵与插画之上 */
.brand-row,
.brand-copy,
.brand-index {
  position: relative;
  z-index: 1;
}

/* 品牌行：40px 圆角方块 + 名称 + 蓝字缀 + 金胶囊 */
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
  /* 主色底白字：两主题同值特殊档 */
  color: #fff;
  font-size: 20px;
  font-weight: 700;
  display: flex;
  align-items: center;
  justify-content: center;
  flex-shrink: 0;
}
/* P11-47：壳组件有一条同名的全局规则会把颜色盖成侧栏文字色，这里必须显式声明 */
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
  color: var(--el-color-primary-light-3);
  letter-spacing: 1px;
  white-space: nowrap;
}
.brand-capsule {
  margin-left: 4px;
  padding: 2px 10px;
  border: 1px solid var(--admin-gold-border);
  border-radius: 999px;
  background: var(--admin-gold-bg);
  color: var(--admin-warn-text);
  font-size: 12px;
  line-height: 18px;
  white-space: nowrap;
}

/* 主文案：眉标 + 标题 + 说明；最大宽 22em 按标题 40px 计 */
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
  white-space: nowrap;
}
.brand-desc {
  margin: 0;
  font-size: 15px;
  line-height: 1.8;
  color: rgba(255, 255, 255, 0.72);
}

/* 模块索引：组名定宽 6em，模块名随宽度自然折行 */
.index-title {
  margin: 0 0 12px;
  font-size: 12px;
  color: rgba(255, 255, 255, 0.5);
}
.index-list {
  list-style: none;
  margin: 0;
  padding: 0;
  display: grid;
  gap: 10px;
}
.index-row {
  display: flex;
  align-items: baseline;
  font-size: 13px;
  line-height: 1.6;
}
.index-group {
  flex: 0 0 6em;
  color: rgba(255, 255, 255, 0.55);
}
.index-items {
  flex: 1;
  min-width: 0;
  color: rgba(255, 255, 255, 0.88);
}

/* 线稿插画「配送路线」：钉在右下角——终点距面板右边 24px、门店中心距底边 35px，右/下略微探出面板被裁切，在文字层之下。
   尺寸分三档固定：模块索引最长一行右端在 x≈575px，门店中心必须落在它右侧才不会压字，面板越窄插画就要越小；
   小于 1280px 时面板放不下，直接不显示。几何关系：right = 24px − 0.15625×宽，bottom = 0.2625×宽 − 35px。 */
.brand-art {
  position: absolute;
  z-index: 0;
  right: -9px;
  bottom: -20px;
  width: 210px;
  height: auto;
  color: var(--el-color-primary-light-5);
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
/* 最内两枚圆环：缩放锚在圆心，呼吸只动 scale 与 opacity；基础不透明度各自记在 --ring-alpha */
.art-ring {
  transform-origin: 168px 392px;
  opacity: var(--ring-alpha);
  animation: art-breathe 6s ease-in-out infinite;
}
.art-ring--1 {
  --ring-alpha: 0.55;
}
.art-ring--2 {
  --ring-alpha: 0.38;
  animation-delay: -3s;
}
/* 路线虚线流动：虚线周期 2 + 9 = 11，位移取 10 个周期，循环首尾无缝 */
.art-route {
  animation: art-flow 12s linear infinite;
}

/* ===== 右：表单面板（随主题） ===== */
.form-panel {
  position: relative;
  display: flex;
  flex-direction: column;
  min-width: 0;
  padding: 48px 56px;
  background: var(--admin-bg);
}
/* 上方留出一行给主题切换钮：极矮窗口下内容列的标题也不会钻到钮底下 */
.form-body {
  flex: 1;
  display: grid;
  place-items: center;
  padding-top: 40px;
}
/* 切换钮的包裹层（P11-47 D-4）：贴表单面板右上角、与面板内边距对齐；定位与进场动画都挂这层，
   按钮本体的按下位移才不会被进场动画的填充压住。line-height 归零，包裹层高度收成按钮本身的 36px */
.login-theme-slot {
  position: absolute;
  top: 48px;
  right: 56px;
  line-height: 0;
}
/* 登录页主题切换钮（P11-47 D-4）：36px 方形幽灵钮。
   类名不与壳顶栏的 theme-toggle 同名——壳组件那条是非 scoped 的全局规则，撞名会被改掉内边距。
   不加过渡：本页动效只许动 transform / opacity。 */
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
  margin-bottom: 28px;
}

/* 表单：标签→输入 8px，字段之间 20px，表单→按钮 28px */
.login-form {
  margin: 0;
}
.login-field + .login-field {
  margin-top: 20px;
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
/* 输入框 44px 高、10px 圆角：直接改组件库输入框的两枚尺寸变量，不碰内层结构 */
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
.login-submit {
  width: 100%;
  height: 44px;
  margin-top: 28px;
  font-size: 15px;
  font-weight: 600;
}
.login-submit:active {
  transform: translateY(1px);
}

/* 结果区（按钮下方 12px）：失败走软底提示条，锁定走一行转述 */
.result-alert {
  display: flex;
  align-items: flex-start;
  gap: 8px;
  margin-top: 12px;
  padding: 10px 12px;
  border: 1px solid var(--admin-danger-border);
  border-radius: 10px;
  background: var(--admin-danger-bg);
  color: var(--admin-danger-text);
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
  color: var(--admin-warn-text);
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

/* 页脚：贴面板底部、与内容列同宽，两端对齐 */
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

/* ===== 动效（P11-47 §3）：进场级联只动 opacity / transform ===== */
.enter {
  animation: enter-up 480ms cubic-bezier(0.16, 1, 0.3, 1) both;
}
.brand-row {
  animation-delay: 0ms;
}
.brand-copy {
  animation-delay: 80ms;
}
.brand-index {
  animation-delay: 160ms;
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
@keyframes art-breathe {
  0%,
  100% {
    transform: scale(1);
    opacity: var(--ring-alpha);
  }
  50% {
    transform: scale(1.04);
    opacity: calc(var(--ring-alpha) + 0.14);
  }
}
@keyframes art-flow {
  to {
    stroke-dashoffset: -110;
  }
}
/* 减弱动效：全部关闭。各块的基础样式本身就是可见、归位的，关掉动画不需要再补复位 */
@media (prefers-reduced-motion: reduce) {
  .enter,
  .art-ring,
  .art-route {
    animation: none;
  }
}

/* ===== 响应式（P11-47 §2） ===== */
/* 小于 960px：单列。品牌面板收成顶部横幅（只留品牌行 + 标题 + 说明），
   表单面板占满余下高度、由内容撑开，内容列仍 384px */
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
  .brand-eyebrow,
  .brand-index {
    display: none;
  }
  .brand-copy {
    margin: 20px 0 0;
  }
  .brand-title {
    font-size: 26px;
  }
}
/* 小于 480px：表单面板收紧内边距 */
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

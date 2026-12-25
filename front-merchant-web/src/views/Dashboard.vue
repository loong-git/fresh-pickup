<template>
  <div class="page">
    <div class="page-head">
      <h2 class="page-title">数据看板</h2>
      <el-tag type="info" effect="plain" size="small">本页只读</el-tag>
    </div>
    <p class="page-note">统计窗口与窗口起始日均以服务端回显为准；四个读数逐键取后端出参，页内不做加减</p>

    <!-- P12-3 第四批 窗口卡：三档点选（7 / 30 / 90 天，默认 7）+ 后端回显行 -->
    <div class="card window-card">
      <div class="window-title">统计窗口（点选切换下方四卡与 Top 商品）</div>
      <div class="window-tabs" role="tablist">
        <button
          v-for="d in daysOptions"
          :key="d"
          type="button"
          class="window-tab"
          :class="{ active: days === d }"
          role="tab"
          :aria-selected="days === d"
          @click="switchDays(d)"
        >近 {{ d }} 天</button>
      </div>
      <div class="window-line">{{ windowLine }}</div>
    </div>

    <!-- P12-3 第四批 四态：loading / forbidden / error / ready -->
    <div v-if="viewState === 'loading'" class="state-box">
      <div class="state-title">正在加载经营读数…</div>
      <div class="state-desc">经营读数读取中，请稍候</div>
    </div>

    <!-- 403 引导态：确定性失败，重试无望，出口是回工作台确认账号状态 -->
    <div v-else-if="viewState === 'forbidden'" class="state-box">
      <div class="state-title">暂无权限查看数据看板</div>
      <div class="state-desc">当前账号不是可查看看板的商家主体，或商家已停业，请回工作台确认账号状态</div>
      <div v-if="forbiddenMessage" class="guide-tip">{{ forbiddenMessage }}</div>
      <div class="error-actions">
        <el-button size="small" @click="goWorkspace">回工作台</el-button>
      </div>
    </div>

    <!-- 错误态：主文案人话 + 第二行后端原文（404 除外）；404 不给重试，给回工作台 -->
    <div v-else-if="viewState === 'error'" class="state-box">
      <div class="state-title">{{ errorLeadText }}</div>
      <div v-if="errorText && errorCode !== 404" class="state-desc">{{ errorText }}</div>
      <div class="error-actions">
        <el-button v-if="errorRetryable && !retryLock" size="small" type="primary" @click="loadStat(true)">点击重试</el-button>
        <el-button v-else-if="errorRetryable" size="small" disabled>{{ retryPillText }}</el-button>
        <el-button v-if="!errorRetryable" size="small" @click="goWorkspace">回工作台</el-button>
      </div>
    </div>

    <template v-else>
      <!-- P12-3 第四批 四卡：label / unit / 值键逐字照契约，值缺失显 --，取消单行走警告配色 -->
      <div class="stat-grid">
        <div
          v-for="c in statCards"
          :key="c.key"
          class="stat-box"
          :class="{ 'stat-box-warn': c.warn }"
        >
          <div class="stat-value" :class="{ 'stat-value-warn': c.warn }">{{ c.value }}</div>
          <div class="stat-unit">{{ c.unit }}</div>
          <div class="stat-label">{{ c.label }}</div>
        </div>
      </div>

      <!-- P12-3 第四批 Top 商品：前 5 行 + 横条（条宽 = 本行金额 ÷ 第一行金额 × 100） -->
      <div class="card top-card">
        <div class="card-head">
          <span class="card-title">Top 商品</span>
          <span class="top-note">按成交金额排序，按商品聚合，最多 5 行；其余商品未列出，故合计可小于上方销售额</span>
        </div>
        <div v-for="(r, i) in topRows" :key="rowKey(r, i)" class="top-row">
          <div class="top-head">
            <span class="top-rank">{{ i + 1 }}</span>
            <span class="top-name">{{ r.dishName }}</span>
            <span class="top-qty">× {{ r.quantity }}</span>
            <span class="top-amount">{{ r.amount }}</span>
          </div>
          <div class="top-bar-track">
            <div class="top-bar" :style="{ width: r.width + '%' }"></div>
          </div>
        </div>
        <div v-if="!topRows.length" class="empty-row">本窗口还没有成交记录</div>
      </div>

      <!-- P12-3 第四批 口径说明：6 段逐字，不得润色 -->
      <div class="card caliber-card">
        <span class="card-title">口径说明</span>
        <span class="caliber-line">我的销售额（商品明细·券前）＝ Σ成交单价×数量，含秒杀价，不含券抵扣</span>
        <span class="caliber-line">平台已收款（订单口径）＝ Σ订单应付，含同一订单里其他商家的明细</span>
        <span class="caliber-line">两个数字天然对不平，差额＝券抵扣＋同单其他商家明细。本期不分摊，分摊随结算（m19+）定义。</span>
        <span class="caliber-line">取消单＝窗口内取消的订单，含未付款自动关单，与上方订单数不是同一分母</span>
        <span class="caliber-line">免费领 0 元单不进本看板：它没有成交金额</span>
        <span class="caliber-foot">本看板只列商品明细口径，不列平台侧金额</span>
      </div>

      <div v-if="readTimeLine" class="refresh-line">{{ readTimeLine }}</div>
    </template>
  </div>
</template>

<script setup>
// P12-3 第四批 商家网页版数据看板（/dashboard）：GET /api/merchant/stat?days= 的四卡 + Top 5 商品 + 口径说明卡。
// 页面纪律：① 四个数逐键取后端出参，页内零加减；② windowStart / days 只认后端回显，页面不推算统计日期；
// ③ 四态互斥 loading | ready | forbidden | error；429 读锁 retryLock（label「经营读数」）。
import { computed, onMounted, onUnmounted, ref } from 'vue'
import { useRouter } from 'vue-router'
import { ElMessage } from 'element-plus'
import {
  getMerchantStat,
  retryAfterOf,
  coolingFullText,
  coolingLeadText,
  cooldownPillText
} from '../api'

const router = useRouter()

// 窗口三档（值域 [1,90] 里三个常用档；缺省 7 与后端默认值一致）
const DAYS_OPTIONS = [7, 30, 90]
// 429 冷却回落档：本端点限流窗口 60 秒
const RETRY_COOLING_SECONDS = 60
const COOLING_LOCK_LABEL = '经营读数'

// 本次请求要下发的窗口天数：生效后由后端回显 days 校正
const days = ref(7)
const daysOptions = DAYS_OPTIONS
// 后端回显的生效窗口（0 = 还没回显）与窗口起点
const echoDays = ref(0)
const windowStart = ref('')
// 四卡原值：逐键对齐后端出参名
const gmvBeforeCoupon = ref('')
const orderCount = ref(null)
const itemCount = ref(null)
const refundCount = ref(null)
const top = ref([])

const viewState = ref('loading')
const errorText = ref('')
const errorCode = ref(0)
const forbiddenMessage = ref('')
const refreshAt = ref(0)

// P12-3 第四批 429 读锁（真值存墙上时钟锚点，retryLock 为每秒派生的剩余秒数）
const retryLock = ref(0)
let retryLockUntil = 0
let retryLockTimer = null

let loadingStat = false
let reloadQueued = false

// 「统计窗口：{windowStart} 起 {days} 天」：两个值都只认后端回显
const windowLine = computed(() => {
  if (!windowStart.value) return '统计窗口：后端未回显起始日'
  const d = echoDays.value > 0 ? echoDays.value : days.value
  return '统计窗口：' + windowStart.value + ' 起 ' + d + ' 天'
})

// 四张卡：label / unit 逐字照契约，值缺失显 '--'
const statCards = computed(() => [
  { key: 'gmv', label: '我的销售额（商品明细·券前）', unit: '元', value: textOf(gmvBeforeCoupon.value), warn: false },
  { key: 'order', label: '订单数', unit: '单', value: textOf(orderCount.value), warn: false },
  { key: 'item', label: '商品件数', unit: '件', value: textOf(itemCount.value), warn: false },
  { key: 'refund', label: '取消单（含未付款）', unit: '单', value: textOf(refundCount.value), warn: true }
])

// Top 5 行：条宽 = 本行金额 ÷ 第一行金额 × 100，取整后夹到 [0,100]
const topRows = computed(() => {
  const list = Array.isArray(top.value) ? top.value.slice(0, 5) : []
  const base = numOf(list.length ? list[0].amount : null)
  return list.map((r, i) => {
    const v = numOf(r && r.amount)
    const ratio = base > 0 ? (v / base) * 100 : 0
    return {
      dishId: r && r.dishId,
      dishName: (r && r.dishName) || '未命名商品',
      quantity: textOf(r && r.quantity),
      amount: textOf(r && r.amount),
      width: Math.max(0, Math.min(100, Math.round(ratio)))
    }
  })
})

// 四路错误文案分流（文案照手机版 errorLeadText 逐字）
const errorLeadText = computed(() => {
  if (errorCode.value === 429) return coolingLeadText(COOLING_LOCK_LABEL)
  if (errorCode.value === 404) return errorText.value
  if (errorCode.value === 500) return '经营读数加载失败，服务端处理出错，稍后重试'
  if (errorCode.value <= 0) return '经营读数加载失败，请检查网络后重试'
  return '经营读数加载失败，请稍后重试'
})
// 403 走 forbidden 态，404 确定性失败重试无望：这两枚不给重试按钮
const errorRetryable = computed(() => errorCode.value !== 403 && errorCode.value !== 404)
const retryPillText = computed(() => cooldownPillText(retryLock.value))

// 「本页读数拉取于 HH:mm:ss」：仅本次请求成功时刻，不参与统计日期推算
const readTimeLine = computed(() => (refreshAt.value ? '本页读数拉取于 ' + formatClock(refreshAt.value) : ''))

// ==================== 429 读锁 ====================
function retryLockRemaining() {
  if (!(retryLockUntil > 0)) return 0
  return Math.max(0, Math.ceil((retryLockUntil - Date.now()) / 1000))
}
function startRetryLock(err) {
  stopRetryLock()
  retryLockUntil = Date.now() + retryAfterOf(err, RETRY_COOLING_SECONDS) * 1000
  retryLock.value = retryLockRemaining()
  retryLockTimer = setInterval(() => {
    retryLock.value = retryLockRemaining()
    if (retryLock.value <= 0) stopRetryLock()
  }, 1000)
}
function stopRetryLock() {
  if (retryLockTimer) { clearInterval(retryLockTimer); retryLockTimer = null }
  retryLockUntil = 0
  retryLock.value = 0
}

// ==================== 数据加载 ====================
async function loadStat(resetView) {
  if (loadingStat) {
    // 在途期间窗口又换一档：排队等收尾后按最新条件重拉
    reloadQueued = true
    return
  }
  loadingStat = true
  const reqDays = days.value
  if (resetView || viewState.value !== 'ready') viewState.value = 'loading'
  try {
    const res = await getMerchantStat({ days: reqDays })
    const data = (res && res.data) || {}
    // 回包晚于换档：整批丢弃，按最新窗口重发，绝不用上一窗口的数渲染当前档
    if (days.value !== reqDays) {
      reloadQueued = true
      return
    }
    // 生效窗口取后端回显（合法值才校正选中档）
    const echo = Number(data.days)
    if (Number.isFinite(echo) && echo >= 1) {
      echoDays.value = echo
      days.value = echo
    }
    windowStart.value = String(data.windowStart || '')
    gmvBeforeCoupon.value = data.gmvBeforeCoupon
    orderCount.value = data.orderCount
    itemCount.value = data.itemCount
    refundCount.value = data.refundCount
    top.value = Array.isArray(data.top) ? data.top : []
    errorText.value = ''
    errorCode.value = 0
    forbiddenMessage.value = ''
    // 只在成功回包时记时刻
    refreshAt.value = Date.now()
    stopRetryLock()
    viewState.value = 'ready'
  } catch (e) {
    if (e && Number(e.code) === 401) {
      // 401 由 api 层统一清态跳登录，本页停在加载态不闪错误卡
      viewState.value = 'loading'
      return
    }
    if (days.value !== reqDays) {
      // 窗口在途期间已变更：这次失败属于旧窗口，按新窗口重发
      reloadQueued = true
      return
    }
    const code = Number((e && e.code) || 0)
    if (code === 403) {
      // 读侧停业闸门 / 非商家主体：确定性失败，给「回工作台」而不是重试按钮
      forbiddenMessage.value = (typeof (e && e.message) === 'string' ? e.message : '').trim()
      errorText.value = ''
      errorCode.value = 403
      stopRetryLock()
      viewState.value = 'forbidden'
      return
    }
    errorText.value = (e && e.message) || ''
    errorCode.value = code
    // 只有 429 起冷却锁：其余失败不锁，避免把网络抖动锁成 60 秒
    if (code === 429) startRetryLock(e)
    else stopRetryLock()
    viewState.value = 'error'
  } finally {
    loadingStat = false
    if (reloadQueued) {
      reloadQueued = false
      loadStat(true)
    }
  }
}

// ==================== 窗口切换 ====================
function switchDays(d) {
  const next = Number(d)
  // 同档点击本来就不发请求，不该被闸门算成「太频繁」
  if (!Number.isFinite(next) || next === days.value) return
  if (retryLock.value > 0) {
    ElMessage(coolingFullText(COOLING_LOCK_LABEL, retryLock.value))
    return
  }
  days.value = next
  loadStat(true)
}

// ==================== 渲染辅助 ====================
function textOf(v) {
  if (v === null || v === undefined || v === '') return '--'
  return String(v)
}
function numOf(v) {
  const n = Number(v)
  return Number.isFinite(n) ? n : 0
}
function rowKey(r, i) {
  const id = r && r.dishId
  return (id === null || id === undefined || id === '') ? 'x' + i : 'd' + id
}
// 时间戳 -> HH:mm:ss（脏值返回空串，模板随之隐藏这一行）
function formatClock(ms) {
  const d = new Date(ms)
  if (!Number.isFinite(d.getTime())) return ''
  const p = (n) => String(n).padStart(2, '0')
  return p(d.getHours()) + ':' + p(d.getMinutes()) + ':' + p(d.getSeconds())
}

// ==================== 跳转 ====================
function goWorkspace() {
  router.push('/workspace')
}

onMounted(() => {
  loadStat(true)
})
onUnmounted(() => {
  stopRetryLock()
})
</script>

<style scoped>
/* P12-3 第四批数据看板样式：色值全走 --mw-* / --el-* 变量，双主题随变量换肤 */
.card {
  background: var(--mw-card);
  border: 1px solid var(--mw-border);
  border-radius: 14px;
  padding: 16px 18px;
  margin-top: 14px;
}
.window-card {
  display: flex;
  flex-direction: column;
  gap: 10px;
}
.window-title {
  font-size: 13px;
  color: var(--el-text-color-secondary);
  line-height: 1.5;
}
.window-tabs {
  display: inline-flex;
  gap: 4px;
  padding: 4px;
  align-self: flex-start;
  border-radius: 10px;
  background: var(--mw-card-soft);
  border: 1px solid var(--mw-border);
}
.window-tab {
  min-width: 92px;
  height: 32px;
  padding: 0 16px;
  border: 0;
  border-radius: 8px;
  background: transparent;
  color: var(--el-text-color-secondary);
  font-size: 13px;
  font-weight: 600;
  cursor: pointer;
}
.window-tab.active {
  background: var(--mw-card);
  color: var(--el-color-primary);
  box-shadow: 0 1px 3px rgba(0, 0, 0, 0.12);
}
.window-line {
  font-size: 13px;
  color: var(--el-text-color-regular);
  line-height: 1.6;
  font-variant-numeric: tabular-nums;
  overflow-wrap: anywhere;
}
.state-box {
  margin-top: 14px;
}
.state-box .state-title {
  margin-bottom: 6px;
}
.guide-tip {
  margin-top: 6px;
  font-size: 12px;
  color: var(--mw-danger-text);
  line-height: 1.5;
  text-align: center;
  overflow-wrap: anywhere;
}
.error-actions {
  margin-top: 14px;
  display: flex;
  justify-content: center;
  gap: 8px;
}
.error-actions .el-button + .el-button {
  margin-left: 0;
}
.stat-grid {
  display: grid;
  grid-template-columns: repeat(4, minmax(0, 1fr));
  gap: 12px;
  margin-top: 14px;
}
.stat-box {
  display: flex;
  flex-direction: column;
  align-items: center;
  gap: 4px;
  background: var(--mw-card);
  border: 1px solid var(--mw-border);
  border-radius: 12px;
  padding: 18px 12px;
}
.stat-box-warn {
  background: var(--mw-warn-bg);
  border-color: var(--mw-warn-border);
}
.stat-value {
  font-size: 24px;
  font-weight: 700;
  line-height: 1.3;
  color: var(--el-text-color-primary);
  font-variant-numeric: tabular-nums;
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
  max-width: 100%;
}
.stat-value-warn {
  color: var(--mw-warn-text);
}
.stat-unit {
  font-size: 12px;
  color: var(--el-text-color-secondary);
  line-height: 1.4;
}
.stat-label {
  font-size: 12px;
  color: var(--el-text-color-regular);
  line-height: 1.4;
  text-align: center;
}
.card-head {
  display: flex;
  flex-direction: column;
  gap: 4px;
  margin-bottom: 6px;
}
.card-title {
  font-size: 14px;
  font-weight: 600;
  color: var(--el-text-color-primary);
  line-height: 1.5;
}
.top-note {
  font-size: 12px;
  color: var(--el-text-color-secondary);
  line-height: 1.5;
}
.top-row {
  padding: 12px 0;
}
.top-row + .top-row {
  border-top: 1px solid var(--el-border-color-lighter);
}
.top-head {
  display: flex;
  align-items: baseline;
  gap: 10px;
}
.top-rank {
  flex-shrink: 0;
  width: 20px;
  height: 20px;
  line-height: 20px;
  text-align: center;
  font-size: 11px;
  font-weight: 700;
  color: var(--el-color-primary);
  background: var(--mw-card-soft);
  border-radius: 6px;
}
.top-name {
  flex: 1;
  min-width: 0;
  font-size: 14px;
  font-weight: 600;
  color: var(--el-text-color-primary);
  line-height: 1.5;
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}
.top-qty {
  flex-shrink: 0;
  font-size: 12px;
  color: var(--el-text-color-secondary);
  line-height: 1.5;
  font-variant-numeric: tabular-nums;
}
.top-amount {
  flex-shrink: 0;
  font-size: 14px;
  font-weight: 700;
  color: var(--el-color-primary);
  line-height: 1.5;
  font-variant-numeric: tabular-nums;
}
.top-bar-track {
  margin-top: 8px;
  height: 8px;
  background: var(--mw-card-soft);
  border-radius: 999px;
  overflow: hidden;
}
.top-bar {
  height: 8px;
  min-width: 3px;
  background: var(--el-color-primary);
  border-radius: 999px;
}
.empty-row {
  padding: 24px 0;
  text-align: center;
  font-size: 13px;
  color: var(--el-text-color-secondary);
}
.caliber-card {
  display: flex;
  flex-direction: column;
  gap: 6px;
  margin-bottom: 20px;
}
.caliber-line {
  font-size: 13px;
  color: var(--el-text-color-regular);
  line-height: 1.7;
}
.caliber-foot {
  font-size: 12px;
  color: var(--el-text-color-secondary);
  line-height: 1.6;
}
.refresh-line {
  margin-top: 14px;
  font-size: 12px;
  color: var(--el-text-color-secondary);
  line-height: 1.4;
  text-align: right;
}
@media (max-width: 900px) {
  .stat-grid {
    grid-template-columns: repeat(2, minmax(0, 1fr));
  }
}
@media (max-width: 600px) {
  .stat-grid {
    grid-template-columns: minmax(0, 1fr);
  }
}
</style>

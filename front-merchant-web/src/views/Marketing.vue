<template>
  <div class="page">
    <div class="page-head">
      <h2 class="page-title">营销参与态</h2>
      <el-tag type="info" effect="plain" size="small">本页只读</el-tag>
    </div>

    <!-- P12-3 第四批 合规提示卡（恒显）：本期后端零报名口，出参只是平台设置的参与位快照 -->
    <div class="notice-card">
      <div class="notice-lead">参与位由平台设置，商家端只读</div>
      <div class="notice-sub">报名与退出随二期商家报名流开放</div>
    </div>

    <!-- P12-3 第四批 四态：loading / forbidden / error / ready -->
    <div v-if="viewState === 'loading'" class="state-box">
      <div class="state-title">正在加载营销参与态…</div>
      <div class="state-desc">营销参与态读取中，请稍候</div>
    </div>

    <!-- 403 引导态：确定性失败，重试无望，出口是回工作台确认账号状态 -->
    <div v-else-if="viewState === 'forbidden'" class="state-box">
      <div class="state-title">暂无权限查看营销参与态</div>
      <div class="state-desc">当前账号不是可查看参与态的商家主体，或商家已停业，请回工作台确认账号状态</div>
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
        <el-button v-if="errorRetryable && !retryLock" size="small" type="primary" @click="loadMarketing(true)">点击重试</el-button>
        <el-button v-else-if="errorRetryable" size="small" disabled>{{ retryPillText }}</el-button>
        <el-button v-if="!errorRetryable" size="small" @click="goWorkspace">回工作台</el-button>
      </div>
    </div>

    <template v-else>
      <!-- P12-3 第四批 秒杀参与态卡：只渲染出参，零判断零合成 -->
      <div class="card block-card">
        <div class="block-head">
          <span class="block-title">秒杀参与态</span>
          <span class="count-tag">已参与 {{ countText(seckillCount) }} 件</span>
        </div>
        <div v-if="seckillTruncated" class="truncate-line">共 {{ seckillCount }} 件，列表展示前 20 件</div>
        <div v-else-if="seckillInconsistent" class="truncate-line">共 {{ seckillCount }} 件与明细条数不符，以平台数据为准</div>

        <div v-for="(it, i) in seckillItems" :key="rowKey('d', it.dishId, i)" class="mk-item">
          <div class="mk-name">{{ nameOf(it.name) }}</div>
          <div class="mk-line">
            <span class="mk-kv">原价 <span class="mk-v">{{ moneyText(it.price) }}</span></span>
            <span class="mk-kv">秒杀价 <span class="mk-v mk-v-price">{{ moneyText(it.seckillPrice) }}</span></span>
            <span class="mk-kv">限购 <span class="mk-v">{{ intText(it.limitBuy) }}</span> 件</span>
          </div>
          <div class="mk-line">
            <span class="mk-kv">上架状态 <span class="mk-v">{{ saleText(it.onSale) }}</span></span>
            <span class="mk-kv">历史累计销量 <span class="mk-v">{{ intText(it.soldCountTotal) }}</span> 件（非本窗口）</span>
          </div>
        </div>

        <div v-if="!seckillItems.length" class="empty-row">本店当前没有平台设置的秒杀商品</div>
      </div>

      <!-- P12-3 第四批 免费领参与态卡：卡头「在架可领」，状态未知值原样透出 -->
      <div class="card block-card">
        <div class="block-head">
          <span class="block-title">免费领参与态</span>
          <span class="count-tag">在架可领 {{ countText(freeClaimCount) }} 件</span>
        </div>
        <div v-if="freeClaimTruncated" class="truncate-line">共 {{ freeClaimCount }} 件，列表展示前 20 件</div>
        <div v-else-if="freeClaimInconsistent" class="truncate-line">共 {{ freeClaimCount }} 件与明细条数不符，以平台数据为准</div>

        <div v-for="(it, i) in freeClaimItems" :key="rowKey('a', it.activityId, i)" class="mk-item">
          <div class="mk-name">{{ nameOf(it.name) }}</div>
          <div class="mk-line">
            <span class="mk-kv">活动状态 <span class="mk-v">{{ statusText(it.activityStatus) }}</span></span>
            <span class="mk-kv">今日额度 <span class="mk-v">{{ intText(it.dailyQuota) }}</span> 份</span>
            <span class="mk-kv">今日已领 <span class="mk-v">{{ intText(it.dailyClaimed) }}</span> 份</span>
          </div>
          <div class="mk-line">
            <span class="mk-kv">满额门槛 <span class="mk-v mk-v-price">{{ moneyText(it.threshold) }}</span></span>
          </div>
        </div>

        <div v-if="!freeClaimItems.length" class="empty-row">本店商品未进入免费领池</div>
      </div>

      <div v-if="refreshLine" class="refresh-line">{{ refreshLine }}</div>
    </template>
  </div>
</template>

<script setup>
// P12-3 第四批 商家网页版营销参与态（/marketing）：GET /api/merchant/marketing 的两块参与快照。
// 只读页：只渲染出参，页内零判断零合成，没有任何写通道（本期不造报名口）。
// 四态互斥 loading | ready | forbidden | error；429 读锁 retryLock（label「营销参与态」）。
import { computed, onMounted, onUnmounted, ref } from 'vue'
import { useRouter } from 'vue-router'
import {
  getMerchantMarketing,
  retryAfterOf,
  coolingLeadText,
  cooldownPillText
} from '../api'

const router = useRouter()

// 429 冷却回落档：本端点限流窗口 60 秒
const RETRY_COOLING_SECONDS = 60
const COOLING_LOCK_LABEL = '营销参与态'

// 上架状态说法（后端出参是数字 0/1 不是布尔）
const ON_SALE_TEXT = { 1: '在售', 0: '已下架' }
// 免费领活动状态（值域外/空值一律原样透出，不替后端猜中文名）
const FREE_STATUS_TEXT = { online: '进行中', offline: '已下线' }

// 两块出参原样收下（count 是真总数、items 上限 20）
const seckillCount = ref(null)
const seckillItems = ref([])
const freeClaimCount = ref(null)
const freeClaimItems = ref([])

const viewState = ref('loading')
const errorText = ref('')
const errorCode = ref(0)
const forbiddenMessage = ref('')
const refreshAt = ref(0)

// P12-3 第四批 429 读锁（真值存墙上时钟锚点，retryLock 为每秒派生的剩余秒数）
const retryLock = ref(0)
let retryLockUntil = 0
let retryLockTimer = null

let loadingMarketing = false
let reloadQueued = false
let queuedView = false

// 截断说明判据：count > items.length 才是被 LIMIT 裁过；count < items.length 是出参自相矛盾
const seckillTruncated = computed(() => countAboveShown(seckillCount.value, seckillItems.value))
const seckillInconsistent = computed(() => countBelowShown(seckillCount.value, seckillItems.value))
const freeClaimTruncated = computed(() => countAboveShown(freeClaimCount.value, freeClaimItems.value))
const freeClaimInconsistent = computed(() => countBelowShown(freeClaimCount.value, freeClaimItems.value))

// 「本页读数拉取于 HH:mm:ss」：仅本次请求成功时刻，不参与任何统计窗口推算
const refreshLine = computed(() => (refreshAt.value ? '本页读数拉取于 ' + formatClock(refreshAt.value) : ''))

// 四路错误文案分流（文案照手机版 errorLeadText 逐字）
const errorLeadText = computed(() => {
  if (errorCode.value === 429) return coolingLeadText(COOLING_LOCK_LABEL)
  if (errorCode.value === 404) return errorText.value
  if (errorCode.value === 500) return '营销参与态加载失败，服务端处理出错，稍后重试'
  if (errorCode.value <= 0) return '营销参与态加载失败，请检查网络后重试'
  return '营销参与态加载失败，请稍后重试'
})
// 403 走 forbidden 态，404 确定性失败重试无望：这两枚不给重试按钮
const errorRetryable = computed(() => errorCode.value !== 403 && errorCode.value !== 404)
const retryPillText = computed(() => cooldownPillText(retryLock.value))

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
async function loadMarketing(forceView) {
  if (loadingMarketing) {
    reloadQueued = true
    if (forceView) queuedView = true
    return
  }
  loadingMarketing = true
  if (forceView || viewState.value !== 'ready') viewState.value = 'loading'
  try {
    const res = await getMerchantMarketing()
    const data = (res && res.data) || {}
    const seckill = (data.seckill && typeof data.seckill === 'object') ? data.seckill : {}
    const freeClaim = (data.freeClaim && typeof data.freeClaim === 'object') ? data.freeClaim : {}
    // count 原样收（null 就是后端没回这一键，显示层出 '--'，不兜 0）
    seckillCount.value = seckill.count
    seckillItems.value = Array.isArray(seckill.items) ? seckill.items : []
    freeClaimCount.value = freeClaim.count
    freeClaimItems.value = Array.isArray(freeClaim.items) ? freeClaim.items : []
    errorText.value = ''
    errorCode.value = 0
    forbiddenMessage.value = ''
    refreshAt.value = Date.now()
    stopRetryLock()
    // 两块都空也仍是 ready：空态是服务端确认过的事实，不是「没拿到数据」
    viewState.value = 'ready'
  } catch (e) {
    if (e && Number(e.code) === 401) {
      // 401 由 api 层统一清态跳登录，本页停在加载态不闪错误卡
      viewState.value = 'loading'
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
    loadingMarketing = false
    if (reloadQueued) {
      const asView = queuedView === true
      reloadQueued = false
      queuedView = false
      loadMarketing(asView)
    }
  }
}

// ==================== 渲染辅助 ====================
function countText(count) {
  if (count === null || count === undefined || count === '') return '--'
  return String(count)
}
function validCount(count) {
  if (count === null || count === undefined || count === '') return null
  const n = Number(count)
  return Number.isFinite(n) ? n : null
}
function shownLength(items) {
  return Array.isArray(items) ? items.length : 0
}
// count 缺失时两句都不出，不把同一个缺失值解释两遍
function countAboveShown(count, items) {
  const n = validCount(count)
  if (n === null) return false
  return n > shownLength(items)
}
function countBelowShown(count, items) {
  const n = validCount(count)
  if (n === null) return false
  return n < shownLength(items)
}
function intText(v) {
  if (v === null || v === undefined || v === '') return '--'
  return String(v)
}
// 金额原样透出；空值显「未设置」而不是 0.00
function moneyText(v) {
  if (v === null || v === undefined || v === '') return '未设置'
  return String(v)
}
function nameOf(v) {
  return (v === null || v === undefined || v === '') ? '未命名商品' : String(v)
}
function saleText(v) {
  const n = Number(v)
  if (Number.isFinite(n) && ON_SALE_TEXT[n] !== undefined) return ON_SALE_TEXT[n]
  return (v === null || v === undefined || v === '') ? '--' : String(v)
}
function statusText(v) {
  const s = (v === null || v === undefined) ? '' : String(v)
  if (!s) return '--'
  return FREE_STATUS_TEXT[s] || s
}
function rowKey(prefix, id, i) {
  return (id === null || id === undefined || id === '') ? 'x' + prefix + i : prefix + id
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
  loadMarketing(true)
})
onUnmounted(() => {
  stopRetryLock()
})
</script>

<style scoped>
/* P12-3 第四批营销参与态样式：色值全走 --mw-* / --el-* 变量，双主题随变量换肤 */
.card {
  background: var(--mw-card);
  border: 1px solid var(--mw-border);
  border-radius: 14px;
  padding: 16px 18px;
  margin-top: 14px;
}
.notice-card {
  margin-top: 14px;
  padding: 14px 18px;
  border-radius: 14px;
  background: var(--mw-ok-bg);
  border: 1px solid var(--mw-ok-border);
}
.notice-lead {
  font-size: 14px;
  font-weight: 700;
  color: var(--mw-ok-text);
  line-height: 1.5;
}
.notice-sub {
  margin-top: 4px;
  font-size: 12px;
  color: var(--el-text-color-secondary);
  line-height: 1.5;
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
.block-head {
  display: flex;
  align-items: center;
  gap: 10px;
  margin-bottom: 6px;
}
.block-title {
  flex: 1;
  min-width: 0;
  font-size: 14px;
  font-weight: 600;
  color: var(--el-text-color-primary);
  line-height: 1.5;
}
.count-tag {
  flex-shrink: 0;
  font-size: 12px;
  font-weight: 600;
  color: var(--el-color-primary);
  background: var(--mw-card-soft);
  border-radius: 6px;
  padding: 2px 10px;
  line-height: 1.5;
}
.truncate-line {
  font-size: 12px;
  color: var(--el-text-color-secondary);
  line-height: 1.6;
}
.mk-item {
  padding: 14px 0;
  border-bottom: 1px solid var(--el-border-color-lighter);
}
.mk-item:last-of-type {
  border-bottom: none;
}
.mk-name {
  font-size: 15px;
  font-weight: 700;
  color: var(--el-text-color-primary);
  line-height: 1.4;
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}
.mk-line {
  display: flex;
  flex-wrap: wrap;
  align-items: baseline;
  gap: 4px 16px;
  margin-top: 6px;
}
.mk-kv {
  font-size: 12px;
  color: var(--el-text-color-secondary);
  line-height: 1.5;
}
.mk-v {
  font-size: 13px;
  font-weight: 600;
  color: var(--el-text-color-primary);
  line-height: 1.5;
  font-variant-numeric: tabular-nums;
}
.mk-v-price {
  color: var(--el-color-primary);
}
.empty-row {
  padding: 24px 0;
  text-align: center;
  font-size: 13px;
  color: var(--el-text-color-secondary);
}
.refresh-line {
  margin-top: 14px;
  font-size: 12px;
  color: var(--el-text-color-secondary);
  line-height: 1.4;
  text-align: right;
}
</style>

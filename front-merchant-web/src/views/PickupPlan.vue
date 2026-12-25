<template>
  <div class="page">
    <div class="page-head">
      <h2 class="page-title">备货单</h2>
      <el-tag type="info" effect="plain" size="small">本页只读</el-tag>
    </div>
    <p class="page-note">按自提点聚合的待备货量；生效日期以服务端回显为准</p>

    <!-- P12-3 第三批：日期区（步进 / 日期选择 / 看明细入口） -->
    <div class="card date-card">
      <div class="date-field-row">
        <span class="date-field-label">自提日期</span>
        <span class="date-default-hint">默认明天</span>
      </div>
      <div class="date-row">
        <el-button class="date-step" @click="stepDay(-1)">前一天</el-button>
        <span class="date-current">{{ effectiveDate || '--' }}</span>
        <el-button class="date-step" @click="stepDay(1)">后一天</el-button>
      </div>
      <div class="date-sub-row">
        <el-button class="date-quick" @click="goToday">今天</el-button>
        <el-date-picker
          v-model="pickModel"
          class="date-picker"
          type="date"
          value-format="YYYY-MM-DD"
          :clearable="false"
          placeholder="选择日期"
        />
        <el-button class="plan-entry" type="primary" plain @click="goOrders">看明细</el-button>
      </div>
    </div>

    <!-- P12-3 第三批 四态：loading / error / empty / ready -->
    <div v-if="viewState === 'loading'" class="state-box">
      <div class="state-title">正在加载备货单…</div>
      <div class="state-desc">备货单读取中，请稍候</div>
    </div>

    <div v-else-if="viewState === 'error'" class="state-box">
      <div class="state-title">{{ errorLeadText }}</div>
      <div v-if="errorText" class="state-desc">{{ errorText }}</div>
      <div class="error-actions">
        <el-button v-if="errorRetryable && !retryLock" size="small" type="primary" @click="loadPlan(true)">点击重试</el-button>
        <el-button v-else-if="errorRetryable" size="small" disabled>{{ retryPillText }}</el-button>
        <el-button v-if="!errorRetryable" size="small" @click="goWorkspace">回工作台</el-button>
      </div>
    </div>

    <div v-else-if="viewState === 'empty'" class="state-box empty-box">
      <div class="state-title">该日无待备货</div>
      <button v-if="probeResult" type="button" class="empty-probe-btn" @click="goProbeWaves">
        {{ probeResult.date }} 波次有 {{ probeResult.orderCount }} 单 › 点击查看
      </button>
      <div v-else-if="probeNoWaves" class="empty-probe-none">近两日波次暂无待备货订单</div>
      <div class="empty-actions">
        <el-button size="small" @click="stepDay(-1)">看前一天</el-button>
        <el-button size="small" @click="stepDay(1)">看后一天</el-button>
      </div>
    </div>

    <template v-else>
      <!-- P12-3 第三批：合计行（店数 = 组数，单数 = Σ 各组 orderCount） -->
      <div v-if="planTotals" class="card totals-card">
        <span class="totals-text">共 {{ planTotals.storeCount }} 店 · {{ planTotals.orderCount }} 单</span>
      </div>

      <div
        v-for="(g, gi) in groups"
        :key="(g.storeId === null || g.storeId === undefined ? 'n' : 's') + g.storeId + '-' + gi"
        class="card group-card"
      >
        <div class="group-head">
          <span class="group-store">{{ storeNameOf(g) }}</span>
          <span class="group-count">{{ countOf(g.orderCount) }} 单</span>
        </div>
        <div
          v-for="(it, ii) in itemsOf(g)"
          :key="(it.dishId == null ? 'x' : it.dishId) + '-' + ii"
          class="plan-line"
        >
          <span class="plan-name">{{ it.dishName || '未命名商品' }}</span>
          <span class="plan-qty">× {{ countOf(it.quantity) }}</span>
        </div>
        <div v-if="!itemsOf(g).length" class="plan-line">
          <span class="plan-empty-line">该自提点暂无条目</span>
        </div>
      </div>

      <!-- P12-3 第三批：导出区（单日导出 / 合并导出 / 展开只读文本 / 常驻 copyHint） -->
      <div class="card export-card">
        <div class="export-actions">
          <el-button
            type="primary"
            :disabled="mergingExport"
            @click="copyPlanText"
          >导出文本</el-button>
          <el-button
            class="export-btn-merge"
            :class="{ 'soft-disabled': mergingExport || copying }"
            :disabled="mergingExport || copying"
            @click="mergeExportTodayTomorrow"
          >{{ mergingExport ? '合并中…' : '合并导出（今天+明天）' }}</el-button>
        </div>
        <button type="button" class="export-toggle" @click="toggleExportText">
          {{ showExportText ? '收起文本' : '展开文本' }}
        </button>
        <div v-if="copyHint" class="copy-hint" :class="{ 'copy-hint-ok': copyOk }">{{ copyHint }}</div>
        <textarea v-if="showExportText" class="export-textarea" :value="planText" readonly></textarea>
      </div>
    </template>
  </div>
</template>

<script setup>
// P12-3 第三批 商家网页版备货单（/pickup-plan）：GET /api/merchant/pickup-plan 按自提点聚合待备货量。
// 生效日期只认后端回显；四态互斥 loading | error | empty | ready；429 读锁 retryLock 覆盖全部日期出口。
import { computed, onMounted, onUnmounted, ref } from 'vue'
import { useRouter } from 'vue-router'
import { ElMessage } from 'element-plus'
import {
  getMerchantPickupPlan,
  retryAfterOf,
  coolingFullText,
  coolingLeadText,
  cooldownPillText
} from '../api'

const router = useRouter()

// 429 冷却回落档：本端点限流窗口 60 秒
const RETRY_COOLING_SECONDS = 60
const COOLING_LOCK_LABEL = '备货单'

// 请求要下发的日期（'' = 不带 date，由后端按「明天」兜底）：只进请求，不参与显示
const queryDate = ref('')
// 后端回显的生效日期：日期条唯一显示源
const effectiveDate = ref('')
const groups = ref([])
const viewState = ref('loading')
const errorText = ref('')
const errorCode = ref(0)

// 导出区状态
const showExportText = ref(false)
const copyHint = ref('')
const copyOk = ref(false)
const mergingExport = ref(false)
const copying = ref(false)

// P12-3 第三批 429 读锁（真值存墙角锚点，retryLock 为每秒派生的剩余秒数）
const retryLock = ref(0)
let retryLockUntil = 0
let retryLockTimer = null

// 空态顺延探测展示态（probeResult 与 probeNoWaves 互斥渲染）
const probeResult = ref(null)
const probeNoWaves = ref(false)

let loadingPlan = false
let reloadQueued = false
let probeSeq = 0

// 合计口径（单源）：storeCount = 组数，orderCount = Σ 各组 orderCount
const planTotals = computed(() => totalsOfGroups(groups.value))

// 单日导出文本：每店头 + 两空格缩进的菜品行 + 末尾合计行
const planText = computed(() => {
  const body = buildPlanText(effectiveDate.value, groups.value)
  if (!body) return ''
  const t = planTotals.value
  return t ? body + '\n合计：' + t.storeCount + ' 店 ' + t.orderCount + ' 单' : body
})

// P12-3 第三批 四路错误文案分流（429 走冷却文案族）
const errorLeadText = computed(() => {
  if (errorCode.value === 429) return coolingLeadText(COOLING_LOCK_LABEL)
  if (errorCode.value === 403) return '暂无权限查看备货单，请回工作台确认账号状态'
  if (errorCode.value === 404) return '备货单接口暂不可用，可能是后端服务还没更新，请稍后重试'
  if (errorCode.value === 500) return '备货单加载失败，服务端处理出错，稍后重试'
  if (errorCode.value <= 0) return '备货单加载失败，请检查网络后重试'
  return '备货单加载失败，请稍后重试'
})
// 只有 403 判死（给回工作台），404 可重试
const errorRetryable = computed(() => errorCode.value !== 403)
const retryPillText = computed(() => cooldownPillText(retryLock.value))

// 日期选择器受控值：选日期前先过 429 闸门，拦下时不改日期
const pickModel = computed({
  get: () => queryDate.value || effectiveDate.value || '',
  set: (v) => {
    const s = String(v || '')
    if (!parseDate(s)) return
    if (retryCoolingBlocked()) return
    queryDate.value = s
    clearProbeState()
    loadPlan(true)
  }
})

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

// 冷却闸门覆盖全部日期出口：拦下时给带秒数提示且不改日期
function retryCoolingBlocked() {
  if (retryLock.value <= 0) return false
  ElMessage(coolingFullText(COOLING_LOCK_LABEL, retryLock.value))
  return true
}

// ==================== 数据加载 ====================
async function loadPlan(resetView) {
  if (loadingPlan) {
    reloadQueued = true
    return
  }
  loadingPlan = true
  const reqDate = queryDate.value
  if (resetView || viewState.value !== 'ready') viewState.value = 'loading'
  try {
    const res = await getMerchantPickupPlan({ date: reqDate })
    const data = (res && res.data) || {}
    // 回包晚于步进/选日期：整批丢弃并按最新日期重发，绝不用旧日期的组渲染新日期
    if (queryDate.value !== reqDate) {
      reloadQueued = true
      return
    }
    // 生效日期取后端回显；回显缺失才退回本次请求值，前端不自行推算
    effectiveDate.value = String(data.date || reqDate || '')
    const gs = Array.isArray(data.groups) ? data.groups : []
    groups.value = gs
    errorText.value = ''
    errorCode.value = 0
    copyHint.value = ''
    copyOk.value = false
    stopRetryLock()
    viewState.value = gs.length ? 'ready' : 'empty'
    probeSeq += 1
    clearProbeState()
    if (!gs.length) probeNextWaves(probeSeq, reqDate)
  } catch (e) {
    if (e && Number(e.code) === 401) {
      // 401 由 api 层统一清态跳登录，本页停在加载态不闪错误卡
      viewState.value = 'loading'
      return
    }
    if (queryDate.value !== reqDate) {
      reloadQueued = true
      return
    }
    errorText.value = (e && e.message) || ''
    errorCode.value = Number((e && e.code) || 0)
    if (errorCode.value === 429) startRetryLock(e)
    else stopRetryLock()
    viewState.value = 'error'
  } finally {
    loadingPlan = false
    if (reloadQueued) {
      reloadQueued = false
      loadPlan(true)
    }
  }
}

// ==================== 空态顺延探测（+1 / +2 并发，只取第一个有单的日期，不自动跳转） ====================
async function probeNextWaves(seq, reqDate) {
  const base = reqDate || effectiveDate.value || todayStr()
  const d = parseDate(base) || newToday()
  const day1 = new Date(d)
  day1.setDate(day1.getDate() + 1)
  const day2 = new Date(d)
  day2.setDate(day2.getDate() + 2)
  const date1 = fmtDate(day1)
  const date2 = fmtDate(day2)
  try {
    const results = await Promise.all([
      getMerchantPickupPlan({ date: date1 }),
      getMerchantPickupPlan({ date: date2 })
    ])
    // 慢回包竞态闸：必须仍命中发起时的那一轮空态
    if (seq !== probeSeq || viewState.value !== 'empty') return
    const wavesOf = (res) => {
      const gs = (res && res.data && Array.isArray(res.data.groups)) ? res.data.groups : []
      return gs.reduce((sum, g) => sum + countOf(g && g.orderCount), 0)
    }
    const n1 = wavesOf(results[0])
    const n2 = wavesOf(results[1])
    if (n1 > 0) probeResult.value = { date: date1, orderCount: n1 }
    else if (n2 > 0) probeResult.value = { date: date2, orderCount: n2 }
    else probeNoWaves.value = true
  } catch (e) {
    // 探测是增益不是必须：失败静默，空态维持原样
  }
}

function goProbeWaves() {
  if (retryCoolingBlocked()) return
  const target = probeResult.value && probeResult.value.date
  if (!target) return
  queryDate.value = target
  clearProbeState()
  loadPlan(true)
}

function clearProbeState() {
  probeResult.value = null
  probeNoWaves.value = false
}

// ==================== 日期步进 / 直选 ====================
function stepDay(delta) {
  if (retryCoolingBlocked()) return
  // 基准优先取本次请求值：慢网连点时回显值还是上一轮，用它会把连点算成同一天
  const base = queryDate.value || effectiveDate.value || todayStr()
  const d = parseDate(base) || newToday()
  d.setDate(d.getDate() + delta)
  queryDate.value = fmtDate(d)
  clearProbeState()
  loadPlan(true)
}

function goToday() {
  if (retryCoolingBlocked()) return
  queryDate.value = todayStr()
  clearProbeState()
  loadPlan(true)
}

function newToday() {
  const n = new Date()
  return new Date(n.getFullYear(), n.getMonth(), n.getDate())
}
function fmtDate(d) {
  return d.getFullYear() + '-' + pad2(d.getMonth() + 1) + '-' + pad2(d.getDate())
}
function pad2(n) {
  return (n < 10 ? '0' : '') + n
}
function todayStr() {
  return fmtDate(newToday())
}
function parseDate(s) {
  const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(String(s || ''))
  if (!m) return null
  const d = new Date(Number(m[1]), Number(m[2]) - 1, Number(m[3]))
  return Number.isNaN(d.getTime()) ? null : d
}

// ==================== 导出文本 ====================
function totalsOfGroups(list) {
  const arr = Array.isArray(list) ? list : []
  if (!arr.length) return null
  return {
    storeCount: arr.length,
    orderCount: arr.reduce((sum, g) => sum + countOf(g && g.orderCount), 0)
  }
}

// 单日与合并导出共用：每店头 `date · storeName`（无 date 则仅店名），菜品行两空格缩进
function buildPlanText(day, list) {
  const arr = Array.isArray(list) ? list : []
  return arr
    .map((g) => {
      const head = day ? day + ' · ' + storeNameOf(g) : storeNameOf(g)
      const lines = itemsOf(g).map((it) => '  ' + (it.dishName || '未命名商品') + ' × ' + countOf(it.quantity))
      return lines.length ? [head].concat(lines).join('\n') : head
    })
    .join('\n')
}

// 网页版剪贴板：navigator.clipboard.writeText，缺失或不安全上下文时抛错走失败分支
async function writeClipboard(text) {
  if (!navigator.clipboard || typeof navigator.clipboard.writeText !== 'function') {
    throw new Error('clipboard unavailable')
  }
  await navigator.clipboard.writeText(text)
}

async function copyPlanText() {
  if (copying.value || mergingExport.value) return
  copying.value = true
  try {
    const text = planText.value
    if (!text) {
      ElMessage('当前没有可导出的备货内容')
      return
    }
    try {
      await writeClipboard(text)
      copyHint.value = '已复制到剪贴板，可粘贴核对'
      copyOk.value = true
      ElMessage('已复制')
    } catch (e) {
      // 失败如实说并展开只读文本供手动复制
      copyHint.value = '复制失败，请手动复制文本框'
      copyOk.value = false
      showExportText.value = true
      ElMessage(copyHint.value)
    }
  } finally {
    copying.value = false
  }
}

function toggleExportText() {
  showExportText.value = !showExportText.value
  if (showExportText.value) {
    copyHint.value = ''
    copyOk.value = false
  }
}

// 合并导出（今天 + 明天）：并发两发，失败点名日期且绝不半份复制
async function mergeExportTodayTomorrow() {
  if (mergingExport.value || copying.value) return
  if (retryCoolingBlocked()) return
  // 单基准派生两天，避免跨午夜窗口被读两次时钟
  const base = newToday()
  const t2 = new Date(base)
  t2.setDate(t2.getDate() + 1)
  const days = [fmtDate(base), fmtDate(t2)]
  const pullOfDay = (day) => getMerchantPickupPlan({ date: day }).then(
    (res) => ({ date: day, res }),
    (err) => ({ date: day, err })
  )
  mergingExport.value = true
  try {
    const pulls = await Promise.all([pullOfDay(days[0]), pullOfDay(days[1])])
    const failed = pulls.filter((p) => p.err)
    if (failed.length) {
      // 401：api 层已统一清态跳登录，本页不叠第二枚提示
      if (failed.some((p) => p.err && Number(p.err.code) === 401)) return
      const hit429 = failed.find((p) => p.err && Number(p.err.code) === 429)
      if (hit429) {
        startRetryLock(hit429.err)
        copyHint.value = coolingFullText('合并导出', retryLock.value)
        copyOk.value = false
        ElMessage(copyHint.value)
        return
      }
      const failMsg = '合并导出失败：' + failed.map((p) => p.date).join('、') + ' 数据获取失败，请逐日导出'
      copyHint.value = failMsg
      copyOk.value = false
      ElMessage(failMsg)
      return
    }
    const segments = pulls.map((p) => {
      const data = (p.res && p.res.data) || {}
      const day = String(data.date || p.date)
      const gs = Array.isArray(data.groups) ? data.groups : []
      const totals = totalsOfGroups(gs)
      let seg = '【' + day + '】'
      const body = buildPlanText(day, gs)
      seg += body ? '\n' + body : '\n该日无待备货'
      if (totals) seg += '\n合计：' + totals.storeCount + ' 店 ' + totals.orderCount + ' 单'
      return seg
    })
    const text = segments.join('\n\n')
    try {
      await writeClipboard(text)
      copyHint.value = '已复制到剪贴板，可粘贴核对'
      copyOk.value = true
      ElMessage('已复制')
    } catch (e) {
      copyHint.value = '复制失败，请改用逐日导出'
      copyOk.value = false
      ElMessage(copyHint.value)
    }
  } finally {
    mergingExport.value = false
  }
}

// ==================== 渲染辅助 ====================
function storeNameOf(g) {
  return (g && (g.storeName || '未指定自提点')) || '未指定自提点'
}
function itemsOf(g) {
  return (g && Array.isArray(g.items)) ? g.items : []
}
function countOf(v) {
  const n = Number(v)
  return Number.isFinite(n) ? n : 0
}

// ==================== 跳转 ====================
function goOrders() {
  // 看明细跳转前也先过 429 闸门
  if (retryCoolingBlocked()) return
  const target = queryDate.value || effectiveDate.value || ''
  router.push({ path: '/plan-orders', query: { date: target } })
}
function goWorkspace() {
  router.push('/workspace')
}

onMounted(() => {
  loadPlan(true)
})

onUnmounted(() => {
  stopRetryLock()
})
</script>

<style scoped>
/* P12-3 第三批备货单样式：色值全走 --mw-* / --el-* 变量，双主题随变量换肤 */
.card {
  background: var(--mw-card);
  border: 1px solid var(--mw-border);
  border-radius: 14px;
  padding: 16px 18px;
  margin-top: 14px;
}
.date-field-row {
  display: flex;
  align-items: baseline;
  gap: 8px;
  margin-bottom: 10px;
}
.date-field-label {
  font-size: 13px;
  color: var(--el-text-color-secondary);
  line-height: 1.4;
}
.date-default-hint {
  font-size: 12px;
  color: var(--el-text-color-placeholder);
  line-height: 1.4;
}
.date-row {
  display: flex;
  align-items: center;
  gap: 12px;
}
.date-row .el-button + .el-button {
  margin-left: 0;
}
.date-step {
  flex-shrink: 0;
}
.date-current {
  flex: 1;
  min-width: 0;
  text-align: center;
  font-size: 20px;
  font-weight: 700;
  color: var(--el-text-color-primary);
  font-variant-numeric: tabular-nums;
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}
.date-sub-row {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 10px;
  margin-top: 12px;
  flex-wrap: wrap;
}
.date-sub-row .el-button {
  margin-left: 0;
}
.date-picker {
  width: 150px;
}
.state-box {
  margin-top: 14px;
}
.state-box .state-title {
  margin-bottom: 6px;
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
.empty-box {
  padding: 48px 40px;
}
.empty-probe-btn {
  margin-top: 10px;
  padding: 6px 14px;
  border: 1px solid var(--el-color-primary);
  border-radius: 999px;
  background: var(--mw-card);
  color: var(--el-color-primary);
  font-size: 13px;
  font-weight: 600;
  line-height: 1.5;
  cursor: pointer;
}
.empty-probe-btn:hover {
  background: var(--mw-card-soft);
}
.empty-probe-none {
  margin-top: 8px;
  font-size: 12px;
  color: var(--el-text-color-placeholder);
  line-height: 1.5;
}
.empty-actions {
  margin-top: 14px;
  display: flex;
  justify-content: center;
  gap: 8px;
}
.empty-actions .el-button + .el-button {
  margin-left: 0;
}
.totals-card {
  display: flex;
  align-items: baseline;
  padding: 12px 18px;
}
.totals-text {
  font-size: 13px;
  font-weight: 600;
  color: var(--el-text-color-regular);
  font-variant-numeric: tabular-nums;
}
.group-card {
  margin-top: 12px;
}
.group-head {
  display: flex;
  align-items: center;
  gap: 12px;
  padding-bottom: 10px;
  border-bottom: 1px solid var(--mw-border);
}
.group-store {
  flex: 1;
  min-width: 0;
  font-size: 15px;
  font-weight: 700;
  color: var(--el-text-color-primary);
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}
.group-count {
  flex-shrink: 0;
  font-size: 12px;
  font-weight: 600;
  color: var(--mw-ok-text);
  background: var(--mw-ok-bg);
  border-radius: 6px;
  padding: 2px 10px;
  line-height: 1.5;
}
.plan-line {
  display: flex;
  align-items: baseline;
  gap: 12px;
  padding: 10px 0;
}
.plan-line + .plan-line {
  border-top: 1px solid var(--el-border-color-lighter);
}
.plan-name {
  flex: 1;
  min-width: 0;
  font-size: 13px;
  color: var(--el-text-color-regular);
  line-height: 1.5;
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}
.plan-qty {
  flex-shrink: 0;
  font-size: 13px;
  font-weight: 700;
  color: var(--el-text-color-primary);
  font-variant-numeric: tabular-nums;
}
.plan-empty-line {
  font-size: 12px;
  color: var(--el-text-color-placeholder);
}
.export-card {
  display: flex;
  flex-direction: column;
  align-items: center;
  gap: 10px;
  margin-bottom: 20px;
}
.export-actions {
  display: flex;
  align-self: stretch;
  gap: 10px;
}
.export-actions .el-button {
  flex: 1;
  margin-left: 0;
}
.export-btn-merge {
  font-size: 13px;
}
.soft-disabled {
  opacity: 0.6;
}
.export-toggle {
  border: 0;
  background: transparent;
  padding: 2px 8px;
  font-size: 12px;
  font-weight: 600;
  color: var(--el-color-primary);
  cursor: pointer;
}
.copy-hint {
  align-self: stretch;
  font-size: 12px;
  color: var(--el-color-danger);
  line-height: 1.5;
  text-align: center;
}
.copy-hint-ok {
  color: var(--el-text-color-secondary);
}
.export-textarea {
  width: 100%;
  min-height: 200px;
  box-sizing: border-box;
  background: var(--mw-card-soft);
  border: 1px solid var(--mw-border);
  border-radius: 10px;
  padding: 10px 12px;
  font-size: 12px;
  color: var(--el-text-color-primary);
  line-height: 1.6;
  font-family: 'SFMono-Regular', Consolas, 'Liberation Mono', Menlo, monospace;
  resize: vertical;
}
</style>

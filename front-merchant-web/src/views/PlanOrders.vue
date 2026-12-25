<template>
  <div class="page">
    <div class="page-head">
      <h2 class="page-title">供货明细</h2>
      <el-tag type="warning" effect="light" size="small">登记缺货会改数据</el-tag>
    </div>
    <p class="page-note">状态 / 日期只交后端过滤；分页与总数以服务端回显为准</p>

    <!-- P12-3 第三批 筛选条：三 tab + 日期 + 清除日期 -->
    <div class="card filter-card">
      <div class="order-tabs" role="tablist">
        <button
          v-for="t in tabs"
          :key="t.key"
          type="button"
          class="order-tab"
          :class="{ active: status === t.key }"
          role="tab"
          :aria-selected="status === t.key"
          @click="switchTab(t.key)"
        >{{ t.label }}</button>
      </div>
      <div class="date-row">
        <span class="picker-label">自提日期</span>
        <el-date-picker
          v-model="dateModel"
          class="date-picker"
          type="date"
          value-format="YYYY-MM-DD"
          clearable
          placeholder="请选择日期"
        />
        <span class="date-echo">{{ dateLabel }}</span>
        <el-button v-if="date" size="small" class="date-clear" @click="clearDate">清除日期</el-button>
      </div>
    </div>

    <!-- P12-3 第三批 四态：loading / error / empty / ready -->
    <div v-if="viewState === 'loading'" class="state-box">
      <div class="state-title">正在加载供货明细…</div>
      <div class="state-desc">供货明细读取中，请稍候</div>
    </div>

    <div v-else-if="viewState === 'error'" class="state-box">
      <div class="state-title">{{ errorLeadText }}</div>
      <div v-if="errorText" class="state-desc">{{ errorText }}</div>
      <div class="error-actions">
        <el-button v-if="errorRetryable && !retryLock" size="small" type="primary" @click="loadList(true)">点击重试</el-button>
        <el-button v-else-if="errorRetryable" size="small" disabled>{{ retryPillText }}</el-button>
        <el-button v-if="!errorRetryable" size="small" @click="goWorkspace">回工作台</el-button>
      </div>
    </div>

    <div v-else-if="viewState === 'empty'" class="state-box empty-box">
      <div class="state-title">当前条件下没有供货明细</div>
      <div v-if="hasFilter" class="error-actions">
        <el-button size="small" @click="resetFilters">清除筛选条件</el-button>
      </div>
    </div>

    <template v-else>
      <div class="list-card">
        <el-table :data="list" class="order-table" :row-key="rowKeyOf">
          <el-table-column label="自提日期" width="110">
            <template #default="{ row }">{{ dayText(row.pickupDate) }}</template>
          </el-table-column>

          <el-table-column label="自提点" min-width="140">
            <template #default="{ row }">{{ storeNameOf(row) }}</template>
          </el-table-column>

          <el-table-column label="商品" min-width="180">
            <template #default="{ row }">{{ dishNameOf(row) }}</template>
          </el-table-column>

          <el-table-column label="数量" width="80">
            <template #default="{ row }">× {{ countOf(row.quantity) }}</template>
          </el-table-column>

          <el-table-column label="小计" width="100">
            <template #default="{ row }">
              <span class="money">¥{{ fmtPrice(lineMoney(row)) }}</span>
            </template>
          </el-table-column>

          <el-table-column label="订单号" width="110">
            <template #default="{ row }">{{ tailOf(row.orderId) }}</template>
          </el-table-column>

          <el-table-column label="下单时间" width="140">
            <template #default="{ row }">{{ timeText(row.createTime) }}</template>
          </el-table-column>

          <el-table-column label="状态" width="150">
            <template #default="{ row }">
              <div class="status-cell">
                <el-tag size="small" type="info" effect="light">{{ statusText(row.status) }}</el-tag>
                <el-tag v-if="showUnpaid(row)" size="small" type="warning" effect="dark">未支付</el-tag>
              </div>
            </template>
          </el-table-column>

          <el-table-column label="缺货" width="130">
            <template #default="{ row }">
              <el-tag v-if="isShortage(row)" size="small" type="danger" effect="light">已登记缺货</el-tag>
              <el-button
                v-else
                size="small"
                plain
                type="primary"
                :class="{ 'soft-disabled': shortageRetryLock > 0 || shortageSubmitting }"
                @click="askRegisterShortage(row)"
              >{{ shortageButtonText }}</el-button>
            </template>
          </el-table-column>
        </el-table>

        <!-- P12-3 第三批 分页：page/size/total 均取后端回显 -->
        <div class="pager-row">
          <el-pagination
            background
            layout="total, sizes, prev, pager, next"
            :total="total"
            :current-page="page"
            :page-size="size"
            :page-sizes="[10, 20, 50]"
            @current-change="onCurrentChange"
            @size-change="onSizeChange"
          />
        </div>
      </div>
    </template>
  </div>
</template>

<script setup>
// P12-3 第三批 商家网页版供货明细（/plan-orders）：GET /api/merchant/order-items 分页列出逐条订单行。
// 状态 / 日期只交后端过滤；page/size/total 以回显为准；缺货登记成功只改这一行（不整表重拉）。
// 429 两把独立锁：读锁 retryLock（供货明细）、写锁 shortageRetryLock（缺货登记）。
import { computed, onMounted, onUnmounted, ref } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { ElMessage, ElMessageBox } from 'element-plus'
import {
  getMerchantOrderItems,
  registerShortage,
  retryAfterOf,
  coolingFullText,
  coolingLeadText,
  cooldownPillText
} from '../api'

const route = useRoute()
const router = useRouter()

// 429 冷却回落档：读侧与写侧各自 60 秒窗口，但锁互相独立
const RETRY_COOLING_SECONDS = 60
const SHORTAGE_RETRY_COOLING_SECONDS = 60
const COOLING_LOCK_LABEL_READ = '供货明细'
const COOLING_LOCK_LABEL_SHORTAGE = '缺货登记'
const FULFILL_STATUS_SHORTAGE = 'shortage'

const STATUS_TEXT = {
  pending_pickup: '待自提',
  completed: '已完成',
  cancelled: '已取消'
}

const tabs = [
  { key: 'all', label: '全部' },
  { key: 'pending_pickup', label: '待自提' },
  { key: 'completed', label: '已完成' }
]

const status = ref('all')
// '' = 不带 date = 不限自提日期（后端无默认值）
const date = ref('')
const list = ref([])
const page = ref(1)
const size = ref(20)
const total = ref(0)
const hasMore = ref(false)
const viewState = ref('loading')
const errorText = ref('')
const errorCode = ref(0)

// 429 读锁
const retryLock = ref(0)
let retryLockUntil = 0
let retryLockTimer = null

// 429 写锁（与读锁各自独立）
const shortageRetryLock = ref(0)
let shortageRetryLockUntil = 0
let shortageRetryLockTimer = null
const shortageSubmitting = ref(false)

let loadingList = false
let reloadQueued = false
// 换每页条数时 EP 可能同 tick 补发 current-change，本轮忽略
let sizeJustChanged = false

const dateLabel = computed(() => date.value || '不限日期')
const hasFilter = computed(() => !!(date.value || status.value !== 'all'))

// 四路错误文案分流（429 走冷却文案族）
const errorLeadText = computed(() => {
  if (errorCode.value === 429) return coolingLeadText(COOLING_LOCK_LABEL_READ)
  if (errorCode.value === 403) return '暂无权限查看供货明细，请回工作台确认账号状态'
  if (errorCode.value === 404) return '供货明细接口暂不可用，可能是后端服务还没更新，请稍后重试'
  if (errorCode.value === 500) return '供货明细加载失败，服务端处理出错，稍后重试'
  if (errorCode.value <= 0) return '供货明细加载失败，请检查网络后重试'
  return '供货明细加载失败，请稍后重试'
})
const errorRetryable = computed(() => errorCode.value !== 403)
const retryPillText = computed(() => cooldownPillText(retryLock.value))

// 写侧按钮在这一屏不带数：秒数只在点击被拦/刚撞 429 的 toast 里出现
const shortageButtonText = computed(() => {
  if (shortageSubmitting.value) return '登记中…'
  if (shortageRetryLock.value > 0) return '冷却中'
  return '登记缺货'
})

// 日期选择器受控值：先校验形状+真实日期，再过 429 闸门
const dateModel = computed({
  get: () => date.value,
  set: (v) => {
    const s = String(v || '')
    // 清空（clearable 触发）走清除日期，同样先过闸门
    if (!s) {
      clearDate()
      return
    }
    if (!isValidDateStr(s)) return
    if (retryCoolingBlocked()) return
    date.value = s
    page.value = 1
    loadList(true)
  }
})

// ==================== 429 读锁 / 写锁 ====================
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

function shortageRetryLockRemaining() {
  if (!(shortageRetryLockUntil > 0)) return 0
  return Math.max(0, Math.ceil((shortageRetryLockUntil - Date.now()) / 1000))
}
function startShortageRetryLock(err) {
  stopShortageRetryLock()
  shortageRetryLockUntil = Date.now() + retryAfterOf(err, SHORTAGE_RETRY_COOLING_SECONDS) * 1000
  shortageRetryLock.value = shortageRetryLockRemaining()
  shortageRetryLockTimer = setInterval(() => {
    shortageRetryLock.value = shortageRetryLockRemaining()
    if (shortageRetryLock.value <= 0) stopShortageRetryLock()
  }, 1000)
}
function stopShortageRetryLock() {
  if (shortageRetryLockTimer) { clearInterval(shortageRetryLockTimer); shortageRetryLockTimer = null }
  shortageRetryLockUntil = 0
  shortageRetryLock.value = 0
}

// 读锁闸门覆盖全部筛选出口：拦下时不改任何筛选值
function retryCoolingBlocked() {
  if (retryLock.value <= 0) return false
  ElMessage(coolingFullText(COOLING_LOCK_LABEL_READ, retryLock.value))
  return true
}

// ==================== 数据加载 ====================
function condKey() {
  return date.value + '|' + status.value + '|' + page.value + '|' + size.value
}

async function loadList(resetView) {
  if (loadingList) {
    reloadQueued = true
    return
  }
  loadingList = true
  const reqKey = condKey()
  if (resetView || viewState.value !== 'ready') viewState.value = 'loading'
  try {
    const res = await getMerchantOrderItems({
      date: date.value,
      status: status.value,
      page: page.value,
      size: size.value
    })
    // 回包晚于条件变更：整批丢弃，按最新条件重发
    if (condKey() !== reqKey) {
      reloadQueued = true
      return
    }
    const data = (res && res.data) || {}
    const rows = Array.isArray(data.list) ? data.list : []
    list.value = rows
    // 分页三值一律以后端回显为准（fence 夹而不拒）
    const echoPage = Number(data.page)
    const echoSize = Number(data.size)
    const echoTotal = Number(data.total)
    page.value = echoPage >= 1 ? echoPage : page.value
    size.value = echoSize >= 1 ? echoSize : size.value
    total.value = Number.isFinite(echoTotal) && echoTotal >= 0 ? echoTotal : rows.length
    hasMore.value = data.hasMore === true || data.hasMore === false
      ? data.hasMore
      : rows.length < total.value
    errorText.value = ''
    errorCode.value = 0
    stopRetryLock()
    viewState.value = rows.length ? 'ready' : 'empty'
  } catch (e) {
    if (e && Number(e.code) === 401) {
      // 401 由 api 层统一清态跳登录，本页停在加载态不闪错误卡
      viewState.value = 'loading'
      return
    }
    if (condKey() !== reqKey) {
      reloadQueued = true
      return
    }
    errorText.value = (e && e.message) || ''
    errorCode.value = Number((e && e.code) || 0)
    if (errorCode.value === 429) startRetryLock(e)
    else stopRetryLock()
    viewState.value = 'error'
  } finally {
    loadingList = false
    if (reloadQueued) {
      reloadQueued = false
      loadList(true)
    }
  }
}

// ==================== 筛选交互 ====================
function switchTab(key) {
  if (status.value === key) return
  if (retryCoolingBlocked()) return
  status.value = key
  page.value = 1
  loadList(true)
}

function clearDate() {
  if (!date.value) return
  if (retryCoolingBlocked()) return
  date.value = ''
  page.value = 1
  loadList(true)
}

function resetFilters() {
  if (retryCoolingBlocked()) return
  status.value = 'all'
  date.value = ''
  page.value = 1
  loadList(true)
}

function onCurrentChange(v) {
  if (sizeJustChanged) return
  const target = Number(v)
  if (!Number.isFinite(target) || target < 1) return
  if (target === page.value) return
  if (retryCoolingBlocked()) return
  page.value = target
  loadList(true)
}

function onSizeChange(v) {
  const target = Number(v)
  if (!Number.isFinite(target) || target < 1) return
  if (retryCoolingBlocked()) return
  sizeJustChanged = true
  setTimeout(() => { sizeJustChanged = false }, 0)
  size.value = target
  page.value = 1
  loadList(true)
}

// ==================== 缺货登记（唯一写操作） ====================
function isShortage(row) {
  return !!(row && row.fulfillStatus === FULFILL_STATUS_SHORTAGE)
}

async function askRegisterShortage(row) {
  // 写侧闸门不静默：带实时剩余秒数的 toast
  if (shortageRetryLock.value > 0) {
    ElMessage(coolingFullText(COOLING_LOCK_LABEL_SHORTAGE, shortageRetryLock.value))
    return
  }
  // 单飞：确认框到回包之间不允许多打一条 PUT
  if (shortageSubmitting.value) return
  if (isShortage(row)) return
  const orderItemId = row && row.orderItemId
  if (orderItemId === null || orderItemId === undefined || orderItemId === '') {
    ElMessage('该行没有明细编号，无法登记缺货')
    return
  }
  try {
    await ElMessageBox.confirm(
      '确认把「' + dishNameOf(row) + '」这一行登记为缺货吗？该行会显示「已登记缺货」标记，'
        + '只改这一行的缺货标记，不改变订单本身的状态（待自提 / 已完成 / 已取消不受影响），本页也没有撤销入口。',
      '登记缺货',
      {
        type: 'warning',
        confirmButtonText: '确认登记',
        cancelButtonText: '再想想',
        closeOnClickModal: false,
        distinguishCancelAndClose: true,
        customClass: 'mw-confirm'
      }
    )
  } catch (e) {
    return
  }
  registerShortageRow(orderItemId)
}

async function registerShortageRow(orderItemId) {
  if (shortageSubmitting.value) return
  shortageSubmitting.value = true
  try {
    // registerShortage 走无 body 的 PUT（不传 data，封装层不会序列化 '{}'）
    const res = await registerShortage(orderItemId)
    markRowShortage(orderItemId)
    ElMessage((res && res.message) || '已登记缺货')
  } catch (e) {
    if (e && Number(e.code) === 401) return
    if (e && Number(e.code) === 429) {
      // 只起写侧那把锁，读锁 retryLock 一个字节都不碰
      startShortageRetryLock(e)
      ElMessage(coolingFullText(COOLING_LOCK_LABEL_SHORTAGE, shortageRetryLock.value))
      return
    }
    ElMessage((e && e.message) || '缺货登记失败，请稍后重试')
  } finally {
    shortageSubmitting.value = false
  }
}

// 成功后只改这一行的 fulfillStatus：换新数组引用，不整表重拉
function markRowShortage(orderItemId) {
  const key = String(orderItemId)
  const idx = list.value.findIndex((r) => String(r && r.orderItemId) === key)
  if (idx < 0) return
  const next = list.value.slice()
  next[idx] = Object.assign({}, next[idx], { fulfillStatus: FULFILL_STATUS_SHORTAGE })
  list.value = next
}

// ==================== 渲染辅助 ====================
function rowKeyOf(row) {
  const id = row && row.orderItemId
  return (id === null || id === undefined || id === '') ? 'x' : 'i' + id
}
function storeNameOf(it) {
  return (it && (it.storeName || '未指定自提点')) || '未指定自提点'
}
function dishNameOf(it) {
  return (it && it.dishName) || '未命名商品'
}
function dayText(v) {
  const s = String(v == null ? '' : v).trim()
  return /^\d{4}-\d{2}-\d{2}$/.test(s) ? s : '日期未回显'
}
// 订单号只留后 6 位并前置省略号表明截断
function tailOf(v) {
  const s = String(v == null ? '' : v).trim()
  if (!s) return '--'
  return s.length <= 6 ? s : '…' + s.slice(-6)
}
// 下单时间：字符串只把 T 换空格截到分钟；数字时间戳走本地分量拼串，不让时区平移一次
function timeText(v) {
  const s = String(v == null ? '' : v).trim()
  if (!s) return '--'
  if (s.indexOf('-') > -1) return s.replace('T', ' ').slice(0, 16)
  const n = Number(s)
  if (!Number.isFinite(n)) return s
  const d = new Date(n)
  if (Number.isNaN(d.getTime())) return s
  const p = (x) => (x < 10 ? '0' : '') + x
  return d.getFullYear() + '-' + p(d.getMonth() + 1) + '-' + p(d.getDate()) + ' ' + p(d.getHours()) + ':' + p(d.getMinutes())
}
function statusText(v) {
  // 字典里没有的状态值原样透出，不替后端猜中文名
  return STATUS_TEXT[v] || (v || '--')
}
function showUnpaid(it) {
  return !!(it && it.payStatus != null && Number(it.payStatus) === 0 && it.status !== 'cancelled')
}
function countOf(v) {
  const n = Number(v)
  return Number.isFinite(n) ? n : 0
}
function fmtPrice(v) {
  const n = Number(v)
  return Number.isFinite(n) ? n.toFixed(2) : '0.00'
}
// 行小计 = 单价 × 数量：先按分取整再还原，避开浮点毛刺
function lineMoney(it) {
  const price = Number(it && it.price)
  const qty = Number(it && it.quantity)
  const p = Number.isFinite(price) ? price : 0
  const q = Number.isFinite(qty) ? qty : 0
  return Math.round(p * q * 100) / 100
}
// 深链日期校验：先验形状，再按本地分量回读确认确有其日（2026-02-30 会被判脏丢掉）
function isValidDateStr(s) {
  const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(String(s || ''))
  if (!m) return false
  const y = Number(m[1])
  const mo = Number(m[2])
  const d = Number(m[3])
  if (mo < 1 || mo > 12 || d < 1 || d > 31) return false
  const dt = new Date(y, mo - 1, d)
  return dt.getFullYear() === y && dt.getMonth() === mo - 1 && dt.getDate() === d
}

function goWorkspace() {
  router.push('/workspace')
}

onMounted(() => {
  // 从 /pickup-plan 带 ?date= 进来：校验通过的日期作初始筛选
  const raw = typeof route.query.date === 'string' ? route.query.date : ''
  date.value = isValidDateStr(raw) ? raw : ''
  loadList(true)
})

onUnmounted(() => {
  stopRetryLock()
  stopShortageRetryLock()
})
</script>

<style scoped>
/* P12-3 第三批供货明细样式：色值全走 --mw-* / --el-* 变量，双主题随变量换肤 */
.card {
  background: var(--mw-card);
  border: 1px solid var(--mw-border);
  border-radius: 14px;
  padding: 16px 18px;
  margin-top: 14px;
}
.filter-card {
  display: flex;
  flex-direction: column;
  gap: 12px;
}
.order-tabs {
  display: inline-flex;
  gap: 4px;
  padding: 4px;
  align-self: flex-start;
  border-radius: 10px;
  background: var(--mw-card-soft);
  border: 1px solid var(--mw-border);
}
.order-tab {
  min-width: 76px;
  height: 32px;
  padding: 0 14px;
  border: 0;
  border-radius: 8px;
  background: transparent;
  color: var(--el-text-color-secondary);
  font-size: 13px;
  font-weight: 600;
  cursor: pointer;
}
.order-tab.active {
  background: var(--mw-card);
  color: var(--el-color-primary);
  box-shadow: 0 1px 3px rgba(0, 0, 0, 0.12);
}
.date-row {
  display: flex;
  align-items: center;
  gap: 10px;
  flex-wrap: wrap;
}
.picker-label {
  font-size: 13px;
  color: var(--el-text-color-secondary);
}
.date-picker {
  width: 150px;
}
.date-echo {
  font-size: 13px;
  color: var(--el-text-color-regular);
  font-variant-numeric: tabular-nums;
}
.date-clear {
  margin-left: 0;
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
.list-card {
  margin-top: 14px;
}
.order-table {
  width: 100%;
  border-radius: 14px;
  overflow: hidden;
}
.money {
  font-weight: 600;
  color: var(--el-color-primary);
  font-variant-numeric: tabular-nums;
}
.status-cell {
  display: flex;
  align-items: center;
  gap: 6px;
  flex-wrap: wrap;
}
.soft-disabled {
  opacity: 0.6;
}
.pager-row {
  display: flex;
  justify-content: flex-end;
  margin-top: 14px;
  padding: 10px 14px;
  background: var(--mw-card);
  border: 1px solid var(--mw-border);
  border-radius: 14px;
}
</style>

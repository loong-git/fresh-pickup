<template>
  <div class="page">
    <div class="page-head">
      <h2 class="page-title">结算账单</h2>
      <el-tag type="info" effect="plain" size="small">本页只读</el-tag>
    </div>

    <!-- P12-3 第五批 记账态说明卡（恒显，不依赖 paidChannelAbsent 做显隐） -->
    <div class="card caliber-card">
      <div class="caliber-title">结算账单</div>
      <div class="caliber-line">记账态：打款通道未接入，金额为平台核算口径；有疑问联系平台运营</div>
      <div class="caliber-line">对账 ✓＝账面金额与已结算明细实时对得上；✗＝对不上（请勿自行改单，直接联系平台）</div>
      <div class="caliber-foot">销售额＝已支付·非缺货·已设供货价的明细按供货价核算；退款冲销计入发生期账单</div>
      <!-- 保证金行：depositAccount 存在且 requiredAmount>0 才显；口径逐字照手机版 -->
      <div v-if="depositAccountText" class="caliber-line deposit-line">{{ depositAccountText }}</div>
    </div>

    <!-- P12-3 第五批 四态：loading / forbidden / error / ready -->
    <div v-if="viewState === 'loading'" class="state-box">
      <div class="state-title">正在加载结算账单…</div>
      <div class="state-desc">结算账单读取中，请稍候</div>
    </div>

    <!-- 403 引导态：确定性失败，出口是回工作台确认账号状态 -->
    <div v-else-if="viewState === 'forbidden'" class="state-box">
      <div class="state-title">暂无权限查看结算账单</div>
      <div class="state-desc">当前账号不是可查看的商家主体，或商家已停业，请回工作台确认账号状态</div>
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
        <el-button v-if="errorRetryable && !retryLock" size="small" type="primary" @click="loadSettlements(true)">点击重试</el-button>
        <el-button v-else-if="errorRetryable" size="small" disabled>{{ retryPillText }}</el-button>
        <el-button v-if="!errorRetryable" size="small" @click="goWorkspace">回工作台</el-button>
      </div>
    </div>

    <template v-else>
      <!-- 空态：清单为空（服务端确认过的事实） -->
      <div v-if="!settlements.length" class="state-box empty-box">
        <div class="state-title">还没有结算账单；账期由平台按期生成后展示在这里</div>
      </div>

      <template v-else>
        <div class="list-card">
          <el-table :data="settlements" class="settle-table" :row-key="rowKeyOf">
            <el-table-column label="账期" min-width="180">
              <template #default="{ row }">{{ periodText(row) }}</template>
            </el-table-column>

            <el-table-column label="状态" width="96">
              <template #default="{ row }">
                <el-tag size="small" :type="statusTagType(row)" effect="light">{{ statusText(row) }}</el-tag>
              </template>
            </el-table-column>

            <el-table-column label="账单号" min-width="160">
              <template #default="{ row }">
                <span class="mono">{{ row.settleNo || '--' }}</span>
              </template>
            </el-table-column>

            <!-- 5 格金额：逐键取后端出参，页内零加减；退款冲销与代扣>0 走警示色 -->
            <el-table-column label="金额（元）" min-width="440">
              <template #default="{ row }">
                <div class="amount-grid">
                  <div class="amount-box">
                    <span class="amount-value">{{ fmtAmount(row.gmvAmount) }}</span>
                    <span class="amount-label">销售额</span>
                  </div>
                  <div class="amount-box">
                    <span class="amount-value amount-value-refund">{{ fmtAmount(row.refundAmount) }}</span>
                    <span class="amount-label">退款冲销</span>
                  </div>
                  <div class="amount-box amount-box-main">
                    <span class="amount-value">{{ fmtAmount(row.netAmount) }}</span>
                    <span class="amount-label">应结净额</span>
                  </div>
                  <div class="amount-box">
                    <span class="amount-value">{{ fmtAmount(row.commission) }}</span>
                    <span class="amount-label">主理人佣金</span>
                  </div>
                  <div class="amount-box">
                    <span class="amount-value" :class="{ 'amount-value-deposit': Number(row.depositAmount) > 0 }">
                      {{ fmtAmount(row.depositAmount) }}
                    </span>
                    <span class="amount-label">本期代扣（MOCK）</span>
                  </div>
                </div>
              </template>
            </el-table-column>

            <el-table-column label="订单数" width="86">
              <template #default="{ row }">{{ textOf(row.orderCount) }} 单</template>
            </el-table-column>

            <el-table-column label="对账" width="130">
              <template #default="{ row }">
                <span :class="row.reconcileOk ? 'reconcile-ok' : 'reconcile-bad'">
                  {{ row.reconcileOk ? '✓ 对账一致' : '✗ 对账异常' }}
                </span>
              </template>
            </el-table-column>

            <el-table-column label="操作" width="86" fixed="right">
              <template #default="{ row }">
                <el-button size="small" plain type="primary" @click="openItems(row)">明细</el-button>
              </template>
            </el-table-column>
          </el-table>

          <!-- 分页：pageNum/pageSize 取后端回显；换页不闪整页 loading -->
          <div class="pager-row">
            <el-pagination
              background
              layout="total, sizes, prev, pager, next"
              :total="total"
              :current-page="pageNum"
              :page-size="pageSize"
              :page-sizes="[10, 20, 50, 100]"
              @current-change="onCurrentChange"
              @size-change="onSizeChange"
            />
          </div>
        </div>
      </template>
    </template>

    <!-- P12-3 第五批 明细弹窗：懒加载 + 缓存；loading / error / empty / 行列表 -->
    <el-dialog v-model="itemsVisible" :title="itemsTitle" width="720px" :close-on-click-modal="false">
      <div v-if="itemsLoading" class="state-box dialog-state">
        <div class="state-title">正在加载明细…</div>
        <div class="state-desc">账单明细读取中，请稍候</div>
      </div>

      <div v-else-if="itemsError" class="state-box dialog-state">
        <div class="state-title detail-fail" @click="retryItems">明细加载失败，点击重试</div>
        <div v-if="itemsErrorText" class="state-desc">{{ itemsErrorText }}</div>
      </div>

      <div v-else-if="itemsLength === 0" class="state-box dialog-state">
        <div class="state-title">本账单没有可展示的明细</div>
      </div>

      <div v-else class="detail-list">
        <div
          v-for="(it, i) in itemsList"
          :key="itemKeyOf(it, i)"
          class="detail-row"
          :class="{ 'detail-row-orphan': it && it.orphan }"
        >
          <div class="detail-line1">
            <span class="detail-name">{{ (it && it.dishName) || '未命名商品' }}</span>
            <span class="detail-subtotal">{{ fmtAmount(it && it.subtotal) }}</span>
          </div>
          <div class="detail-line2">
            供货价 {{ fmtSupply(it && it.supplyPrice) }} × {{ textOf(it && it.qty) }}
            · 订单 {{ (it && it.orderId) || '--' }}
            · {{ payStatusText(it && it.payStatus) }} · {{ fulfillText(it && it.fulfillStatus) }}
          </div>
          <div v-if="it && it.orphan" class="detail-orphan">
            ⚠ 订单已不存在，本行不计入对账口径，请联系平台运营
          </div>
        </div>
      </div>
    </el-dialog>
  </div>
</template>

<script setup>
// P12-3 第五批 商家网页版结算账单（/settlements）：GET /api/merchant/settlements 分页列表 +
// 点「明细」GET /api/merchant/settlements/{id}/items 懒加载缓存。只读页，无任何写通道。
// 四态互斥 loading | ready | forbidden | error；429 读锁 retryLock（label「结算账单」）。
import { computed, onMounted, onUnmounted, ref } from 'vue'
import { useRouter } from 'vue-router'
import { ElMessage } from 'element-plus'
import {
  getMerchantSettlements,
  getMerchantSettlementItems,
  retryAfterOf,
  coolingFullText,
  coolingLeadText,
  cooldownPillText
} from '../api'

const router = useRouter()

// 429 冷却回落档：两读端点限流窗口均为 60 秒
const RETRY_COOLING_SECONDS = 60
const COOLING_LOCK_LABEL = '结算账单'

const PAY_STATUS_TEXT = { 1: '已支付', 2: '已退款' }

const settlements = ref([])
const depositAccount = ref(null)
const pageNum = ref(1)
const pageSize = ref(20)
const total = ref(0)

const viewState = ref('loading')
const errorText = ref('')
const errorCode = ref(0)
const forbiddenMessage = ref('')

// 429 读锁（真值存墙上时钟锚点，retryLock 为每秒派生的剩余秒数）
const retryLock = ref(0)
let retryLockUntil = 0
let retryLockTimer = null

// 明细弹窗态：itemsBySettle 缓存 / itemsLoading / itemsFailed 按账单 id 记
const itemsVisible = ref(false)
const itemsRow = ref(null)
const itemsBySettle = ref({})
const itemsLoadingById = ref({})
const itemsFailedById = ref({})
const itemsErrorById = ref({})
let loadingList = false
let reloadQueued = false
let sizeJustChanged = false

// 保证金行（depositAccount 存在且 requiredAmount>0 才显；status 只转述三态词）
const depositAccountText = computed(() => {
  const a = depositAccount.value
  if (!a || a.requiredAmount === null || a.requiredAmount === undefined) return ''
  const required = Number(a.requiredAmount)
  if (!(required > 0)) return ''
  const statusText = a.status === 'active' ? '正常' : a.status === 'arrears' ? '欠费待补' : (a.status || '--')
  return '保证金：档位 ' + fmtAmount(a.requiredAmount) + ' 元（'
    + (a.category || '未标类目') + '）· 已缴 ' + fmtAmount(a.paidAmount) + ' 元 · ' + statusText
    + ' · 已缴不足时生成账期自动代扣（MOCK 模拟通道，无真实资金流）'
})

// 四路错误文案分流（429 走冷却文案族）
const errorLeadText = computed(() => {
  if (errorCode.value === 429) return coolingLeadText(COOLING_LOCK_LABEL)
  if (errorCode.value === 404) return errorText.value
  if (errorCode.value === 500) return '结算账单加载失败，服务端处理出错，稍后重试'
  if (errorCode.value <= 0) return '结算账单加载失败，请检查网络后重试'
  return '结算账单加载失败，请稍后重试'
})
const errorRetryable = computed(() => errorCode.value !== 403 && errorCode.value !== 404)
const retryPillText = computed(() => cooldownPillText(retryLock.value))

// 弹窗当前行对应的明细态
const activeId = computed(() => (itemsRow.value ? itemsRow.value.id : null))
const itemsTitle = computed(() => {
  const r = itemsRow.value
  return r ? '账单明细 · ' + (r.settleNo || '--') : '账单明细'
})
const itemsLoading = computed(() => activeId.value !== null && itemsLoadingById.value[activeId.value] === true)
const itemsError = computed(() => activeId.value !== null && itemsFailedById.value[activeId.value] === true)
const itemsErrorText = computed(() => {
  if (activeId.value === null) return ''
  return itemsErrorById.value[activeId.value] || ''
})
const itemsList = computed(() => {
  if (activeId.value === null) return []
  const cached = itemsBySettle.value[activeId.value]
  return Array.isArray(cached) ? cached : []
})
const itemsLength = computed(() => itemsList.value.length)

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
// 读锁闸门覆盖换页/换档位出口：拦下时带实时剩余秒数 toast
function retryCoolingBlocked() {
  if (retryLock.value <= 0) return false
  ElMessage(coolingFullText(COOLING_LOCK_LABEL, retryLock.value))
  return true
}

// ==================== 数据加载 ====================
function condKey() {
  return pageNum.value + '|' + pageSize.value
}

async function loadSettlements(resetView) {
  if (loadingList) {
    reloadQueued = true
    return
  }
  loadingList = true
  const reqKey = condKey()
  if (resetView || viewState.value !== 'ready') viewState.value = 'loading'
  try {
    const res = await getMerchantSettlements({ pageNum: pageNum.value, pageSize: pageSize.value })
    // 回包晚于换页/换档位：整批丢弃，按最新条件重发
    if (condKey() !== reqKey) {
      reloadQueued = true
      return
    }
    const payload = (res && res.data) || {}
    const rows = Array.isArray(payload.list) ? payload.list : []
    settlements.value = rows
    depositAccount.value = payload.depositAccount === undefined ? null : payload.depositAccount
    const echoTotal = Number(payload.total)
    total.value = Number.isFinite(echoTotal) && echoTotal >= 0 ? echoTotal : rows.length
    // pageNum/pageSize 只认后端回显（合法值才校正）
    const echoPage = Number(payload.pageNum)
    const echoSize = Number(payload.pageSize)
    if (Number.isFinite(echoPage) && echoPage >= 1) pageNum.value = echoPage
    if (Number.isFinite(echoSize) && echoSize >= 1) pageSize.value = echoSize
    errorText.value = ''
    errorCode.value = 0
    forbiddenMessage.value = ''
    stopRetryLock()
    viewState.value = 'ready'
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
    // 失败清空列表与总数（四态互斥，错误卡整屏替换 ready 态）
    settlements.value = []
    depositAccount.value = null
    total.value = 0
    const code = Number((e && e.code) || 0)
    if (code === 403) {
      forbiddenMessage.value = (typeof (e && e.message) === 'string' ? e.message : '').trim()
      errorText.value = ''
      errorCode.value = 403
      stopRetryLock()
      viewState.value = 'forbidden'
      return
    }
    errorText.value = (e && e.message) || ''
    errorCode.value = code
    if (code === 429) startRetryLock(e)
    else stopRetryLock()
    viewState.value = 'error'
  } finally {
    loadingList = false
    if (reloadQueued) {
      reloadQueued = false
      loadSettlements(false)
    }
  }
}

// ==================== 分页 ====================
function onCurrentChange(v) {
  if (sizeJustChanged) return
  const target = Number(v)
  if (!Number.isFinite(target) || target < 1 || target === pageNum.value) return
  if (retryCoolingBlocked()) return
  pageNum.value = target
  // 换页留在 ready 原地换数据，不闪整页 loading
  loadSettlements(false)
}
function onSizeChange(v) {
  const target = Number(v)
  if (!Number.isFinite(target) || target < 1 || target === pageSize.value) return
  if (retryCoolingBlocked()) return
  sizeJustChanged = true
  setTimeout(() => { sizeJustChanged = false }, 0)
  pageSize.value = target
  pageNum.value = 1
  loadSettlements(false)
}

// ==================== 明细弹窗（懒加载 + 缓存） ====================
function openItems(row) {
  const id = row && row.id
  if (id === null || id === undefined) return
  itemsRow.value = row
  itemsVisible.value = true
  // 已缓存成功结果：直接展示不重发
  if (Array.isArray(itemsBySettle.value[id])) return
  loadItems(row, true)
}
function retryItems() {
  const row = itemsRow.value
  if (!row || row.id === null || row.id === undefined) return
  loadItems(row, true)
}
function loadItems(row, force) {
  const id = row && row.id
  if (id === null || id === undefined) return
  if (itemsLoadingById.value[id] === true) return
  if (!force && Array.isArray(itemsBySettle.value[id])) return
  itemsLoadingById.value = { ...itemsLoadingById.value, [id]: true }
  itemsFailedById.value = { ...itemsFailedById.value, [id]: false }
  itemsErrorById.value = { ...itemsErrorById.value, [id]: '' }
  Promise.resolve()
    .then(() => getMerchantSettlementItems(id))
    .then((res) => {
      const rows = (res && Array.isArray(res.data)) ? res.data : []
      itemsBySettle.value = { ...itemsBySettle.value, [id]: rows }
    })
    .catch((e) => {
      if (e && Number(e.code) === 401) return
      itemsFailedById.value = { ...itemsFailedById.value, [id]: true }
      itemsErrorById.value = { ...itemsErrorById.value, [id]: (e && e.message) || '' }
    })
    .finally(() => {
      const next = { ...itemsLoadingById.value }
      delete next[id]
      itemsLoadingById.value = next
    })
}

// ==================== 渲染辅助 ====================
function rowKeyOf(row) {
  const id = row && row.id
  return (id === null || id === undefined || id === '') ? 'x' : 's' + id
}
function itemKeyOf(it, i) {
  const id = it && it.itemId
  return (id === null || id === undefined || id === '') ? 'x' + i : 'i' + id
}
function periodText(s) {
  if (!s || (!s.periodStart && !s.periodEnd)) return '账期 --'
  return '账期 ' + (s.periodStart || '--') + ' ~ ' + (s.periodEnd || '--')
}
function statusText(s) {
  if (!s || !s.status) return '--'
  return s.status === 'accounted' ? '记账态' : s.status
}
function statusTagType(s) {
  return s && s.status === 'accounted' ? 'success' : 'info'
}
// 金额两位小数；缺失显 '--' 不兜 0
function fmtAmount(v) {
  if (v === null || v === undefined || v === '') return '--'
  const n = Number(v)
  return Number.isFinite(n) ? n.toFixed(2) : '--'
}
// 明细供货价带 ¥ 前缀；未被后端回显时显 '--'
function fmtSupply(v) {
  if (v === null || v === undefined || v === '') return '--'
  const n = Number(v)
  return Number.isFinite(n) ? '¥' + n.toFixed(2) : '--'
}
function textOf(v) {
  if (v === null || v === undefined || v === '') return '--'
  return String(v)
}
function payStatusText(v) {
  // null（孤儿行）显 '--' 不落「未支付」
  if (v === null || v === undefined || v === '') return '--'
  return PAY_STATUS_TEXT[v] || '未支付'
}
function fulfillText(v) {
  return v === 'shortage' ? '缺货' : '正常'
}

// ==================== 跳转 ====================
function goWorkspace() {
  router.push('/workspace')
}

onMounted(() => {
  loadSettlements(true)
})
onUnmounted(() => {
  stopRetryLock()
})
</script>

<style scoped>
/* P12-3 第五批结算账单样式：色值全走 --mw-* / --el-* 变量，双主题随变量换肤 */
.card {
  background: var(--mw-card);
  border: 1px solid var(--mw-border);
  border-radius: 14px;
  padding: 16px 18px;
  margin-top: 14px;
}
.caliber-card {
  display: flex;
  flex-direction: column;
  gap: 8px;
}
.caliber-title {
  font-size: 15px;
  font-weight: 700;
  color: var(--el-text-color-primary);
  line-height: 1.5;
}
.caliber-line {
  font-size: 13px;
  color: var(--el-text-color-regular);
  line-height: 1.7;
  overflow-wrap: anywhere;
}
.caliber-foot {
  font-size: 12px;
  color: var(--el-text-color-secondary);
  line-height: 1.6;
  overflow-wrap: anywhere;
}
.deposit-line {
  color: var(--mw-warn-text);
}
.state-box {
  margin-top: 14px;
}
.state-box .state-title {
  margin-bottom: 6px;
}
.empty-box {
  padding: 48px 40px;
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
.list-card {
  margin-top: 14px;
}
.settle-table {
  width: 100%;
}
.mono {
  font-variant-numeric: tabular-nums;
  overflow-wrap: anywhere;
}
.amount-grid {
  display: grid;
  grid-template-columns: repeat(5, minmax(0, 1fr));
  gap: 6px;
}
.amount-box {
  display: flex;
  flex-direction: column;
  gap: 2px;
  padding: 6px 8px;
  border-radius: 8px;
  background: var(--mw-card-soft);
  min-width: 0;
}
.amount-box-main {
  background: var(--mw-active-bg);
}
.amount-value {
  font-size: 13px;
  font-weight: 700;
  color: var(--el-text-color-primary);
  font-variant-numeric: tabular-nums;
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}
.amount-value-refund {
  color: var(--mw-danger-text);
}
.amount-value-deposit {
  color: var(--mw-warn-text);
}
.amount-label {
  font-size: 11px;
  color: var(--el-text-color-secondary);
  line-height: 1.4;
  white-space: nowrap;
}
.reconcile-ok {
  font-size: 12px;
  color: var(--mw-ok-text);
  font-variant-numeric: tabular-nums;
}
.reconcile-bad {
  font-size: 12px;
  font-weight: 600;
  color: var(--mw-danger-text);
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
.dialog-state {
  padding: 28px 20px;
  margin-top: 0;
}
.detail-fail {
  cursor: pointer;
  color: var(--mw-danger-text);
}
.detail-list {
  display: flex;
  flex-direction: column;
  gap: 2px;
}
.detail-row {
  padding: 12px 4px;
  border-bottom: 1px solid var(--el-border-color-lighter);
}
.detail-row:last-of-type {
  border-bottom: none;
}
.detail-row-orphan {
  padding-left: 10px;
  border-left: 3px solid var(--mw-danger-border);
  background: var(--mw-danger-bg);
}
.detail-line1 {
  display: flex;
  align-items: baseline;
  gap: 12px;
}
.detail-name {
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
.detail-subtotal {
  flex-shrink: 0;
  font-size: 14px;
  font-weight: 700;
  color: var(--el-text-color-primary);
  font-variant-numeric: tabular-nums;
}
.detail-line2 {
  margin-top: 4px;
  font-size: 12px;
  color: var(--el-text-color-secondary);
  line-height: 1.6;
  font-variant-numeric: tabular-nums;
  overflow-wrap: anywhere;
}
.detail-orphan {
  margin-top: 4px;
  font-size: 12px;
  color: var(--mw-danger-text);
  line-height: 1.5;
}
</style>

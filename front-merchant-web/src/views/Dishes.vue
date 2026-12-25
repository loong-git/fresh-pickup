<template>
  <div class="page">
    <div class="page-head">
      <h2 class="page-title">商品管理</h2>
      <el-tag type="danger" effect="dark" size="small">本页会改数据</el-tag>
    </div>

    <p class="page-note">供货价由平台运营维护，商家只读不可改；未设供货价的商品不进结算聚合</p>

    <!-- P12-3 商家生命周期状态只读透出（写入口「新增」旁边；真判归服务端） -->
    <div v-if="merchantStatus && merchantStatus !== 'active'" class="gate-tip">商家当前状态：{{ statusText }}</div>

    <!-- P12-3 筛选区：关键字 + 三 tab + 类目（全部条件交 GET /api/merchant/dishes，页内不二次过滤） -->
    <div class="card filter-card">
      <div class="filter-row">
        <el-input
          v-model="keyword"
          class="search-input"
          placeholder="搜索商品名称"
          @keyup.enter="applyFilters"
        />
        <el-button type="primary" @click="applyFilters">搜索</el-button>
        <el-button v-if="keyword || appliedKeyword" @click="clearKeyword">清空</el-button>
        <!-- 新增：写闸门只做视觉置灰，点击由 goCreate 里 toast 指路（不加原生 disabled，保留可点 + 解释） -->
        <el-button class="btn-add" :class="{ 'soft-disabled': writeBlocked }" @click="goCreate">新增</el-button>
      </div>

      <div class="dish-tabs" role="tablist">
        <button
          v-for="t in tabs"
          :key="t.key"
          type="button"
          class="dish-tab"
          :class="{ active: tab === t.key }"
          role="tab"
          :aria-selected="tab === t.key"
          @click="switchTab(t.key)"
        >{{ t.label }}</button>
      </div>

      <!-- 类目下拉：首项「全部类目」+ 字典项；字典失败只降级不挡列表，提示行可点重试 -->
      <div class="cat-row">
        <span class="cat-label">类目</span>
        <el-select v-model="categoryDraft" class="cat-select" placeholder="全部类目" @change="onCategoryChange">
          <el-option label="全部类目" value="" />
          <el-option v-for="c in categories" :key="c.code" :label="c.name" :value="c.code" />
        </el-select>
        <span v-if="categoriesHint" class="cat-hint" @click="retryCategories">{{ categoriesHint }}</span>
      </div>
    </div>

    <!-- 加载中 -->
    <div v-if="viewState === 'loading'" class="state-box">
      <div class="state-title">正在加载商品…</div>
      <div class="state-desc">商品列表读取中，请稍候</div>
    </div>

    <!-- 错误态：主文案人话 + 第二行后端原文；403/404 给「回工作台」，其余给「点击重试」（429 带冷却） -->
    <div v-else-if="viewState === 'error'" class="state-box">
      <div class="state-title">{{ errorLeadText }}</div>
      <div v-if="errorText" class="state-desc">{{ errorText }}</div>
      <div class="error-actions">
        <el-button v-if="errorRetryable && !retryLock" size="small" type="primary" @click="loadDishes(true)">点击重试</el-button>
        <el-button v-else-if="errorRetryable" size="small" disabled>{{ retryPillText }}</el-button>
        <el-button v-if="!errorRetryable" size="small" @click="goWorkspace">回工作台</el-button>
      </div>
    </div>

    <!-- 就绪：列表 / 空态 -->
    <template v-else>
      <div v-if="dishes.length > 0" class="list-card">
        <el-table :data="dishes" class="dish-table" row-key="id" @row-click="goEdit">
          <el-table-column label="商品" min-width="280">
            <template #default="{ row }">
              <div class="dish-cell">
                <div class="dish-img" :style="{ backgroundColor: row.bgColor || '' }">
                  <img
                    v-if="previewUrl(row.image) && !imgFail[row.id]"
                    class="dish-photo"
                    :src="previewUrl(row.image)"
                    alt=""
                    @error="onImgFail(row.id)"
                  />
                  <span v-else class="dish-emoji">{{ row.emoji }}</span>
                </div>
                <div class="dish-body">
                  <div class="dish-title-row">
                    <span class="dish-name">{{ row.name }}</span>
                    <el-tooltip
                      v-if="isRejected(row)"
                      :content="'驳回理由：' + (row.auditReason || '（运营未留理由）')"
                      placement="top"
                    >
                      <el-tag type="warning" size="small" effect="dark" class="reject-tag">已驳回</el-tag>
                    </el-tooltip>
                  </div>
                  <span v-if="isRejected(row) && row.auditReason" class="dish-reject-reason">驳回理由：{{ row.auditReason }}</span>
                </div>
              </div>
            </template>
          </el-table-column>

          <el-table-column label="类目" min-width="110">
            <template #default="{ row }">{{ categoryText(row.category) }}</template>
          </el-table-column>

          <el-table-column label="库存" min-width="120">
            <template #default="{ row }">
              <span :class="{ 'stock-low': isStockLow(row) }">{{ row.stock }}</span>
              <span v-if="isStockLow(row)" class="stock-low-hint">库存偏低</span>
            </template>
          </el-table-column>

          <el-table-column label="限购 / 单位" min-width="120">
            <template #default="{ row }">限购 {{ row.limitBuy }} / {{ row.unit }}</template>
          </el-table-column>

          <el-table-column label="价格" min-width="110">
            <template #default="{ row }">¥{{ fmtPrice(row.price) }} /{{ row.unit }}</template>
          </el-table-column>

          <el-table-column label="供货价" min-width="110">
            <template #default="{ row }">
              <el-tooltip v-if="row.supplyPrice == null || row.supplyPrice === ''" content="未设供货价的商品不进结算聚合" placement="top">
                <span class="muted">—</span>
              </el-tooltip>
              <span v-else>{{ fmtSupply(row.supplyPrice) }}</span>
            </template>
          </el-table-column>

          <el-table-column label="状态" min-width="90">
            <template #default="{ row }">
              <el-tag :type="isOnSale(row) ? 'success' : 'info'" size="small" effect="light">{{ isOnSale(row) ? '在售' : '已下架' }}</el-tag>
            </template>
          </el-table-column>

          <el-table-column label="操作" width="250" fixed="right">
            <template #default="{ row }">
              <!-- 操作区整块 stop：行点击=编辑，点钮不跳编辑页（编辑钮除外） -->
              <div class="row-actions" @click.stop>
                <el-button size="small" @click="goEdit(row)">编辑</el-button>
                <el-button
                  size="small"
                  :type="isOnSale(row) ? 'warning' : 'success'"
                  plain
                  :class="{ 'soft-disabled': quickBusyId !== null || quickCooling }"
                  @click="quickToggleSale(row)"
                >{{ quickBusyId === row.id && quickBusyOp === 'sale' ? '处理中…' : (isOnSale(row) ? '下架' : '上架') }}</el-button>
                <el-dropdown v-if="!writeBlocked" trigger="click" @command="(cmd) => onStockCommand(row, cmd)">
                  <el-button
                    size="small"
                    plain
                    :class="{ 'soft-disabled': quickBusyId !== null || quickCooling }"
                  >{{ quickBusyId === row.id && quickBusyOp === 'stock' ? '处理中…' : '库存' }}</el-button>
                  <template #dropdown>
                    <el-dropdown-menu>
                      <el-dropdown-item command="plus10">＋10 库存</el-dropdown-item>
                      <el-dropdown-item command="plus50">＋50 库存</el-dropdown-item>
                      <!-- 第三项动态：有库存→清零售罄 / 库存 0→库存已是 0 / 读数异常→指路编辑页；
                           不做原生 disabled（保留可点 + toast 解释，与手机版一致） -->
                      <el-dropdown-item command="clear">{{ stockThirdLabel(row) }}</el-dropdown-item>
                      <el-dropdown-item command="edit" divided>去编辑页精调</el-dropdown-item>
                    </el-dropdown-menu>
                  </template>
                </el-dropdown>
                <!-- 写闸门预判：非 active 商家点库存只 toast 指路（不加原生 disabled，保留可点 + 解释） -->
                <el-button
                  v-else
                  size="small"
                  plain
                  :class="{ 'soft-disabled': quickBusyId !== null || quickCooling }"
                  @click="onStockEntryClick(row)"
                >{{ quickBusyId === row.id && quickBusyOp === 'stock' ? '处理中…' : '库存' }}</el-button>
              </div>
            </template>
          </el-table-column>
        </el-table>
      </div>

      <!-- 空态：有筛选 → 清筛引导；无筛选 → 新增引导 -->
      <div v-else class="state-box empty-box">
        <div class="state-title">{{ hasFilter ? '没有符合条件的商品，换个筛选条件试试' : '还没有商品，先上新第一条吧' }}</div>
        <div class="error-actions">
          <el-button v-if="hasFilter" size="small" @click="resetFilters">清空筛选条件</el-button>
          <el-button v-else :class="{ 'soft-disabled': writeBlocked }" size="small" type="primary" @click="goCreate">新增商品</el-button>
        </div>
      </div>
    </template>
  </div>
</template>

<script>
// P12-3 筛选态放模块级（普通 script 顶层）：去新增/编辑页会把本页组件实例替换掉，
// 模块级才能跨实例保留筛选（编辑页返回保留筛选、新增返回清筛选，手机版 _resetFiltersOnReturn 语义）
import { reactive } from 'vue'
const pageState = reactive({ tab: 'all', keyword: '', appliedKeyword: '', category: '' })
let resetOnReturn = false
</script>

<script setup>
// P12-3 第二批 商家网页版商品列表（/dishes）：三 tab + 类目 + 关键字全部交后端，本页只渲染不二次过滤。
// 四路分流错误态；429 读锁 retryLock / 类目锁 catRetryLock / 行级写锁 sale·stock 各自独立；
// 行级写成功就地改行（不重拉列表）；非 active 商家写入口拦截并 toast 解释。
import { computed, onMounted, onUnmounted, reactive, ref } from 'vue'
import { useRouter } from 'vue-router'
import { ElMessage, ElMessageBox } from 'element-plus'
import {
  getMerchantDishes,
  getDishCategories,
  getMerchantMe,
  merchantFileUrl,
  merchantStatusText,
  retryAfterOf,
  coolingFullText,
  coolingLeadText,
  cooldownPillText,
  setMerchantDishOnSale,
  adjustMerchantDishStock
} from '../api'

const router = useRouter()

// 429 回落档：列表读 60s（USER 30 次/分）；类目字典 60s（IP 10 次/分）；行级写 60s（USER 10 次/分）
const RETRY_COOLING_SECONDS = 60
const CATEGORY_RETRY_FALLBACK_SECONDS = 60
const QUICK_WRITE_GATE_FALLBACK_SECONDS = RETRY_COOLING_SECONDS
const STOCK_LOW_THRESHOLD = 5

// 行级写锁锁名（与编辑页同名，同一把桶同一句说法）
const QUICK_LOCK_LABEL = {
  sale: '上下架',
  stock: '库存调整'
}

const tabs = [
  { key: 'all', label: '全部' },
  { key: 'on_sale', label: '在售' },
  { key: 'off_sale', label: '已下架' }
]

const tab = computed(() => pageState.tab)
const keyword = computed({
  get: () => pageState.keyword,
  set: (v) => { pageState.keyword = v }
})
const appliedKeyword = computed(() => pageState.appliedKeyword)
// categoryDraft 是下拉的绑定值；pageState.category 是已生效的筛选值（冷却拦下时回滚 draft 回到它）
const categoryDraft = ref(pageState.category)

const categories = ref([])
const categoriesError = ref('')
const categoriesDegraded = ref(false)
const categoriesDegradedReason = ref('')
const catRetryLock = ref(0)
let catRetryLockUntil = 0
let catRetryLockTimer = null
let catRetryBackendSeconds = 0

const dishes = ref([])
const imgFail = ref({})
const viewState = ref('loading')
const errorText = ref('')
const errorCode = ref(0)
const retryLock = ref(0)
let retryLockUntil = 0
let retryLockTimer = null

let loadingList = false
let reloadQueued = false

const merchant = ref(null)
const merchantStatus = computed(() => (merchant.value && merchant.value.status) || '')
const statusText = computed(() => merchantStatusText(merchantStatus.value))
// 写闸门预判：有快照且 status 非 active 即锁（无快照不预判）；真判归服务端
const writeBlocked = computed(() => !!(merchant.value && merchant.value.status && merchant.value.status !== 'active'))

// 行级快改
const quickBusyId = ref(null)
const quickBusyOp = ref('')
const writeGates = reactive({
  sale: { retryAt: 0, seconds: 0 },
  stock: { retryAt: 0, seconds: 0 }
})
let writeGatesTimer = null

const hasFilter = computed(() => !!(appliedKeyword.value || pageState.category || tab.value !== 'all'))

const errorLeadText = computed(() => {
  if (errorCode.value === 429) return coolingLeadText('商品列表')
  if (errorCode.value === 403) return '暂无权限查看商品，请回工作台确认账号状态'
  if (errorCode.value === 404) return '没有查到商品数据，请回工作台重新进入'
  if (errorCode.value === 500) return '商品加载失败，服务端处理出错，稍后重试'
  if (errorCode.value <= 0) return '商品加载失败，请检查网络后重试'
  return '商品加载失败，请稍后重试'
})
const errorRetryable = computed(() => errorCode.value !== 403 && errorCode.value !== 404)
const retryPillText = computed(() => cooldownPillText(retryLock.value))

const categoriesHint = computed(() => {
  if (categoriesDegraded.value) {
    if (categoriesDegradedReason.value !== 'rate-limited') return '类目字典暂不可用，当前为内置分类，点击重试'
    return catRetryLock.value > 0 && catRetryBackendSeconds > 0
      ? coolingFullText('类目', catRetryLock.value)
      : coolingLeadText('类目')
  }
  return categoriesError.value ? '类目加载失败：' + categoriesError.value + '，点击重试' : ''
})

const quickCooling = computed(() => Object.keys(writeGates).some((k) => writeGateRemaining(k) > 0))

// ==================== 429 锁（锚点 + 派生读数） ====================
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

function catRetryLockRemaining() {
  if (!(catRetryLockUntil > 0)) return 0
  return Math.max(0, Math.ceil((catRetryLockUntil - Date.now()) / 1000))
}
function startCatRetryLock(backendRetryAfterSeconds) {
  stopCatRetryLock()
  const n = Number(backendRetryAfterSeconds)
  const fromBackend = Number.isFinite(n) && n > 0
  const secs = fromBackend ? Math.ceil(n) : 0
  catRetryLockUntil = Date.now() + (fromBackend ? secs : CATEGORY_RETRY_FALLBACK_SECONDS) * 1000
  catRetryLock.value = catRetryLockRemaining()
  catRetryBackendSeconds = secs
  catRetryLockTimer = setInterval(() => {
    catRetryLock.value = catRetryLockRemaining()
    if (catRetryLock.value <= 0) stopCatRetryLock()
  }, 1000)
}
function stopCatRetryLock() {
  if (catRetryLockTimer) { clearInterval(catRetryLockTimer); catRetryLockTimer = null }
  catRetryLockUntil = 0
  catRetryLock.value = 0
  catRetryBackendSeconds = 0
}

function writeGateRemaining(key) {
  const at = writeGates[key].retryAt
  if (!(at > 0)) return 0
  return Math.max(0, Math.ceil((at - Date.now()) / 1000))
}
function startWriteGate(key, err) {
  writeGates[key].retryAt = Date.now() + retryAfterOf(err, QUICK_WRITE_GATE_FALLBACK_SECONDS) * 1000
  writeGates[key].seconds = writeGateRemaining(key)
  if (!writeGatesTimer) writeGatesTimer = setInterval(tickWriteGates, 1000)
}
function tickWriteGates() {
  let live = 0
  Object.keys(writeGates).forEach((k) => {
    const g = writeGates[k]
    if (!(g.retryAt > 0)) return
    g.seconds = writeGateRemaining(k)
    if (g.seconds > 0) live++
    else g.retryAt = 0
  })
  if (!live) stopWriteGatesTimer()
}
function stopWriteGatesTimer() {
  if (writeGatesTimer) { clearInterval(writeGatesTimer); writeGatesTimer = null }
}
function stopWriteGates() {
  Object.keys(writeGates).forEach((k) => {
    writeGates[k].retryAt = 0
    writeGates[k].seconds = 0
  })
  stopWriteGatesTimer()
  quickBusyId.value = null
  quickBusyOp.value = ''
}

// ==================== 数据加载 ====================
async function loadCategories() {
  try {
    const res = await getDishCategories()
    const list = (res && Array.isArray(res.data)) ? res.data : []
    categories.value = list
      .map((d) => ({ code: String((d && d.definition) || '').replace(/^code:/, '').trim(), name: (d && d.word) || '' }))
      .filter((c) => c.code)
    categoriesDegraded.value = !!(res && res.degraded)
    categoriesDegradedReason.value = (res && res.degraded && res.degradedReason) || ''
    if (categoriesDegradedReason.value === 'rate-limited') startCatRetryLock(res && res.degradedRetryAfterSeconds)
    else stopCatRetryLock()
    categoriesError.value = ''
  } catch (e) {
    categoriesDegraded.value = false
    categoriesDegradedReason.value = ''
    categoriesError.value = (e && e.message) || '未知错误'
  }
}

function retryCategories() {
  if (catRetryLock.value > 0) {
    ElMessage(coolingLeadText('类目'))
    return
  }
  loadCategories()
}

async function syncMerchantSnapshot() {
  try {
    const res = await getMerchantMe()
    const me = (res && res.data) || null
    if (me && me.role === 'merchant') merchant.value = me
  } catch (e) {
    // 快照拉不到维持原值，不打扰列表页
  }
}

async function loadDishes(resetView) {
  if (loadingList) {
    reloadQueued = true
    return
  }
  loadingList = true
  if (resetView || viewState.value !== 'ready') viewState.value = 'loading'
  try {
    const res = await getMerchantDishes({ tab: tab.value, category: pageState.category, keyword: appliedKeyword.value })
    dishes.value = (res && Array.isArray(res.data)) ? res.data : []
    imgFail.value = {}
    errorText.value = ''
    errorCode.value = 0
    stopRetryLock()
    viewState.value = 'ready'
  } catch (e) {
    if (e && e.code === 401) {
      // 跳转清态由 api 层做完，这里停在加载态不闪错误卡
      viewState.value = 'loading'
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
      loadDishes(true)
    }
  }
}

// ==================== 筛选交互（keyword / appliedKeyword 双真值） ====================
function commitKeyword() {
  pageState.appliedKeyword = (pageState.keyword || '').trim()
}

// 冷却闸门覆盖所有筛选出口：拦下时不改任何筛选值
function retryCoolingBlocked() {
  if (retryLock.value <= 0) return false
  ElMessage(coolingFullText('商品列表', retryLock.value))
  return true
}

function applyFilters() {
  if (retryCoolingBlocked()) return
  commitKeyword()
  loadDishes(true)
}

function clearKeyword() {
  if (retryCoolingBlocked()) return
  pageState.keyword = ''
  pageState.appliedKeyword = ''
  loadDishes(true)
}

function switchTab(key) {
  if (pageState.tab === key) return
  if (retryCoolingBlocked()) return
  commitKeyword()
  pageState.tab = key
  loadDishes(true)
}

function onCategoryChange() {
  // 冷却闸门拦下时把下拉回滚到已生效值，保持显示值与列表同源
  if (retryCoolingBlocked()) {
    categoryDraft.value = pageState.category
    return
  }
  commitKeyword()
  pageState.category = categoryDraft.value
  loadDishes(true)
}

function resetFilters() {
  if (retryCoolingBlocked()) return
  pageState.tab = 'all'
  pageState.category = ''
  categoryDraft.value = ''
  pageState.keyword = ''
  pageState.appliedKeyword = ''
  loadDishes(true)
}

// ==================== 渲染辅助 ====================
function previewUrl(u) {
  return merchantFileUrl(u)
}
function onImgFail(id) {
  imgFail.value = { ...imgFail.value, [id]: true }
}
function isOnSale(d) {
  return Number(d && d.onSale) === 1
}
function isRejected(d) {
  return !!(d && d.auditStatus === 'rejected')
}
function isStockLow(d) {
  const n = Number(d && d.stock)
  return Number.isFinite(n) && n > 0 && n <= STOCK_LOW_THRESHOLD
}
function categoryText(code) {
  const hit = categories.value.find((c) => c.code === code)
  return hit ? hit.name : (code || '未分类')
}
function fmtPrice(v) {
  const n = Number(v)
  return Number.isFinite(n) ? n.toFixed(2) : '0.00'
}
function fmtSupply(v) {
  if (v === null || v === undefined || v === '') return '—'
  const n = Number(v)
  return Number.isFinite(n) ? '¥' + n.toFixed(2) : '—'
}

// ==================== 跳转 ====================
function goEdit(d) {
  if (!d) return
  resetOnReturn = false
  router.push('/dishes/' + d.id + '/edit')
}
function goWorkspace() {
  router.push('/workspace')
}
function goCreate() {
  if (writeBlocked.value) {
    ElMessage('商家当前' + (statusText.value || '非正常营业') + '，暂不能新增商品')
    return
  }
  // 新增返回后清空筛选（新行按 id 升序落在最末，带筛选回去看不见）
  resetOnReturn = true
  router.push('/dishes/new')
}

// ==================== 行级快改 ====================
async function quickToggleSale(d) {
  if (quickBusyId.value !== null) return
  if (writeBlocked.value) {
    ElMessage('商家当前' + (statusText.value || '非正常营业') + '，暂不能上下架商品')
    return
  }
  const gateLeft = writeGateRemaining('sale')
  if (gateLeft > 0) {
    ElMessage(coolingFullText(QUICK_LOCK_LABEL.sale, gateLeft))
    return
  }
  const target = isOnSale(d) ? 0 : 1
  if (target === 0) {
    const ok = await confirmQuickOffSale()
    if (!ok) return
  }
  quickBusyId.value = d.id
  quickBusyOp.value = 'sale'
  try {
    await setMerchantDishOnSale(d.id, target)
    patchDishRow(d.id, { onSale: target })
    ElMessage(target === 1 ? '已上架' : '已下架')
  } catch (e) {
    if (e && e.code === 429) {
      startWriteGate('sale', e)
      ElMessage(coolingFullText(QUICK_LOCK_LABEL.sale, writeGateRemaining('sale')))
      return
    }
    ElMessage((e && e.message) || '操作失败，请稍后重试')
  } finally {
    quickBusyId.value = null
    quickBusyOp.value = ''
  }
}

function confirmQuickOffSale() {
  return new Promise((resolve) => {
    ElMessageBox.confirm('下架后 C 端不可下单并撤出推荐位', '下架商品', {
      type: 'warning',
      confirmButtonText: '确认下架',
      cancelButtonText: '不下架',
      closeOnClickModal: false,
      distinguishCancelAndClose: true,
      customClass: 'mw-confirm'
    }).then(() => resolve(true)).catch(() => resolve(false))
  })
}

function stockThirdLabel(d) {
  const stock = Number(d && d.stock)
  const stockValid = Number.isFinite(stock) && stock >= 0
  const canClear = stockValid && stock > 0
  const isZero = stockValid && stock === 0
  return canClear ? '清零售罄' : (isZero ? '库存已是 0' : '库存读数异常，去编辑页查看')
}

// 写闸门：非 active 商家点库存钮只 toast 指路（不用原生 disabled 吞掉提示）
function onStockEntryClick() {
  if (quickBusyId.value !== null) return
  if (!writeBlocked.value) return
  ElMessage('商家当前' + (statusText.value || '非正常营业') + '，暂不能调整库存')
}

function onStockCommand(d, cmd) {
  if (quickBusyId.value !== null) return
  if (cmd === 'edit') {
    goEdit(d)
    return
  }
  if (writeBlocked.value) {
    ElMessage('商家当前' + (statusText.value || '非正常营业') + '，暂不能调整库存')
    return
  }
  const stock = Number(d && d.stock)
  const stockValid = Number.isFinite(stock) && stock >= 0
  const canClear = stockValid && stock > 0
  const isZero = stockValid && stock === 0
  if (cmd === 'clear') {
    if (!canClear) {
      ElMessage(isZero ? '当前库存已是 0' : '库存读数异常，请去编辑页查看后调整')
      return
    }
    const clearDelta = -Number(d.stock)
    if (Math.abs(clearDelta) > 1000) {
      ElMessage('单次库存调整不能超过 ±1000，请进编辑页分次调整')
      return
    }
    sendQuickStock(d, clearDelta)
    return
  }
  if (cmd === 'plus10') sendQuickStock(d, 10)
  if (cmd === 'plus50') sendQuickStock(d, 50)
}

async function sendQuickStock(d, delta) {
  const gateLeft = writeGateRemaining('stock')
  if (gateLeft > 0) {
    ElMessage(coolingFullText(QUICK_LOCK_LABEL.stock, gateLeft))
    return
  }
  quickBusyId.value = d.id
  quickBusyOp.value = 'stock'
  try {
    const res = await adjustMerchantDishStock(d.id, delta)
    const real = Number(res && res.data)
    if (Number.isFinite(real)) patchDishRow(d.id, { stock: real })
    ElMessage(Number.isFinite(real) ? '库存已更新（' + real + ' 件）' : ((res && res.message) || '库存已更新'))
  } catch (e) {
    if (e && e.code === 429) {
      startWriteGate('stock', e)
      ElMessage(coolingFullText(QUICK_LOCK_LABEL.stock, writeGateRemaining('stock')))
      return
    }
    ElMessage((e && e.message) || '库存调整失败，请稍后重试')
  } finally {
    quickBusyId.value = null
    quickBusyOp.value = ''
  }
}

// 行级回写：换新引用，不整表重拉
function patchDishRow(id, patch) {
  const key = String(id)
  const idx = dishes.value.findIndex((r) => String(r && r.id) === key)
  if (idx < 0) return
  const next = dishes.value.slice()
  next[idx] = Object.assign({}, next[idx], patch)
  dishes.value = next
}

onMounted(() => {
  // 从新增页返回：清空筛选 + 回顶 + 重拉（手机版 _resetFiltersOnReturn 语义）；从编辑页返回保持筛选
  if (resetOnReturn) {
    resetOnReturn = false
    pageState.tab = 'all'
    pageState.category = ''
    categoryDraft.value = ''
    pageState.keyword = ''
    pageState.appliedKeyword = ''
    try {
      const scroller = document.querySelector('.console-content')
      if (scroller) scroller.scrollTop = 0
    } catch (e) {
      // 滚不动只是少了个回顶，不影响列表加载
    }
  }
  loadCategories()
  loadDishes(true)
  syncMerchantSnapshot()
})

onUnmounted(() => {
  stopRetryLock()
  stopCatRetryLock()
  stopWriteGates()
})
</script>

<style scoped>
/* P12-3 第二批商品列表样式：色值全走 --mw-* / --el-* 变量，双主题随变量换肤 */
.gate-tip {
  margin: 10px 0 0;
  font-size: 13px;
  color: var(--el-color-danger);
  line-height: 1.6;
}
.card {
  background: var(--mw-card);
  border: 1px solid var(--mw-border);
  border-radius: 14px;
  padding: 16px 18px;
  margin-top: 14px;
}
.filter-row {
  display: flex;
  align-items: center;
  gap: 8px;
  flex-wrap: wrap;
}
.search-input {
  width: 280px;
  max-width: 100%;
}
.btn-add {
  margin-left: auto;
}
.soft-disabled {
  opacity: 0.6;
}
.dish-tabs {
  display: inline-flex;
  gap: 4px;
  padding: 4px;
  margin-top: 14px;
  border-radius: 10px;
  background: var(--mw-card-soft);
  border: 1px solid var(--mw-border);
}
.dish-tab {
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
.dish-tab.active {
  background: var(--mw-card);
  color: var(--el-color-primary);
  box-shadow: 0 1px 3px rgba(0, 0, 0, 0.12);
}
.cat-row {
  display: flex;
  align-items: center;
  gap: 10px;
  margin-top: 14px;
  flex-wrap: wrap;
}
.cat-label {
  font-size: 13px;
  color: var(--el-text-color-secondary);
}
.cat-select {
  width: 200px;
}
.cat-hint {
  font-size: 12px;
  color: var(--el-color-danger);
  cursor: pointer;
  line-height: 1.5;
}
.list-card {
  margin-top: 14px;
}
.dish-table {
  width: 100%;
  border-radius: 14px;
  overflow: hidden;
}
.dish-cell {
  display: flex;
  align-items: center;
  gap: 12px;
  min-width: 0;
}
.dish-img {
  width: 48px;
  height: 48px;
  flex-shrink: 0;
  border-radius: 10px;
  background: var(--mw-card-soft);
  overflow: hidden;
  display: flex;
  align-items: center;
  justify-content: center;
}
.dish-photo {
  width: 48px;
  height: 48px;
  object-fit: cover;
  display: block;
}
.dish-emoji {
  font-size: 24px;
  line-height: 1;
}
.dish-body {
  min-width: 0;
  display: flex;
  flex-direction: column;
  gap: 4px;
}
.dish-title-row {
  display: flex;
  align-items: center;
  gap: 8px;
}
.dish-name {
  font-size: 14px;
  font-weight: 600;
  color: var(--el-text-color-primary);
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}
.reject-tag {
  flex-shrink: 0;
}
.dish-reject-reason {
  font-size: 12px;
  color: var(--el-color-danger);
  line-height: 1.5;
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}
.stock-low {
  color: var(--el-color-warning);
  font-weight: 600;
}
.stock-low-hint {
  margin-left: 6px;
  font-size: 12px;
  color: var(--el-color-warning);
}
.muted {
  color: var(--el-text-color-secondary);
}
.row-actions {
  display: flex;
  align-items: center;
  gap: 6px;
  white-space: nowrap;
}
.row-actions .el-button + .el-button {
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
.empty-box {
  padding: 48px 40px;
}
</style>

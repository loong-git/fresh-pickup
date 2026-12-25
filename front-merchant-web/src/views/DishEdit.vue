<template>
  <div class="page">
    <div class="page-head">
      <h2 class="page-title">{{ isEdit ? '编辑商品' : '新增商品' }}</h2>
      <el-tag type="danger" effect="dark" size="small">本页会改数据</el-tag>
      <el-button class="back-btn" size="small" @click="leaveToList">返回列表</el-button>
    </div>

    <!-- P12-3 写闸门红条：403 或 商家状态非 active → 展示原因（sticky 常驻视口） -->
    <div v-if="writeBlocked" class="block-card">
      <span>{{ blockReason }}</span>
    </div>

    <!-- 编辑态详情加载中 / 可重试 -->
    <div v-if="viewState === 'loading'" class="state-box">
      <div class="state-title">正在加载商品…</div>
      <div class="state-desc">商品详情读取中，请稍候</div>
    </div>
    <div v-else-if="viewState === 'error'" class="state-box">
      <div class="state-title">{{ errorText || '商品加载失败，请检查网络' }}</div>
      <div class="error-actions">
        <el-button size="small" type="primary" @click="loadDish">点击重试</el-button>
      </div>
    </div>

    <template v-else>
      <!-- 审核驳回横幅（编辑态展示；改品不会洗白驳回状态） -->
      <div v-if="isEdit && auditStatus === 'rejected'" class="audit-reject-card">
        <div class="audit-reject-title">⚠ 该商品已被平台运营驳回</div>
        <div class="audit-reject-reason">驳回理由：{{ auditReason || '（运营未留理由）' }}</div>
        <div class="audit-reject-hint">驳回期间 C 端看不到也买不了该商品；修改并保存商品不会改变驳回状态，恢复请联系平台运营处理。</div>
      </div>

      <!-- 表单卡 -->
      <div class="card form-card">
        <div class="field-row" :class="{ 'field-error': errorKey === 'name' }">
          <label class="field-label" for="de-name">名称</label>
          <el-input id="de-name" v-model="form.name" class="field-input" maxlength="100" placeholder="必填，如 山东红富士苹果" />
        </div>

        <div class="field-row" :class="{ 'field-error': errorKey === 'price' }">
          <label class="field-label" for="de-price">价格</label>
          <div class="price-wrap">
            <el-input
              id="de-price"
              v-model="form.price"
              class="field-input"
              :disabled="isSeckill"
              :placeholder="isSeckill ? '秒杀商品挂牌价由运营维护' : '必填，单位元'"
            />
            <span class="field-suffix">元</span>
          </div>
        </div>
        <p v-if="isSeckill" class="field-hint price-seckill-hint">该商品参与平台秒杀，成交价按秒杀价结算；调价请联系运营</p>

        <div class="field-row" :class="{ 'field-error': errorKey === 'unit' }">
          <label class="field-label" for="de-unit">单位</label>
          <el-input id="de-unit" v-model="form.unit" class="field-input" maxlength="20" placeholder="必填，如 斤 / 盒 / 份" />
        </div>

        <div class="field-row" :class="{ 'field-error': errorKey === 'category' }">
          <label class="field-label">类目</label>
          <el-select v-model="form.category" class="field-input" placeholder="请选择类目">
            <el-option label="请选择类目" value="" />
            <el-option v-for="c in categoryOptions" :key="c.code" :label="c.name" :value="c.code" />
          </el-select>
        </div>
        <p v-if="categoriesHint" class="field-hint field-hint-warn" @click="retryCategories">{{ categoriesHint }}</p>

        <!-- 库存：新增带初值（POST 必填）；编辑只给增量区（PUT 见 stock 非 null 即 400） -->
        <div v-if="!isEdit" class="field-row" :class="{ 'field-error': errorKey === 'stock' }">
          <label class="field-label" for="de-stock">库存</label>
          <el-input id="de-stock" ref="stockInput" v-model="form.stock" class="field-input" type="number" placeholder="必填，0~99999" />
        </div>
        <div v-else>
          <div class="field-row field-row-wrap">
            <span class="field-label">库存</span>
            <span class="stock-now">当前 {{ currentStock }}</span>
            <div class="sign-btns">
              <button type="button" class="sign-btn" :class="{ active: stockSign === 'plus' }" @click="setStockSign('plus')">＋</button>
              <button type="button" class="sign-btn" :class="{ active: stockSign === 'minus' }" @click="setStockSign('minus')">−</button>
            </div>
            <span class="stock-sign-echo">{{ stockSign === 'minus' ? '−' : '＋' }}</span>
            <el-input v-model="stockDelta" class="stock-input" type="number" placeholder="数量" @keyup.enter="adjustStock" />
            <el-button
              class="btn-sub"
              :class="{ 'soft-disabled': adjusting || writeBlocked || leaving || writeGates.stock.seconds > 0 }"
              @click="adjustStock"
            >{{ adjusting ? '调整中…' : (writeGates.stock.seconds > 0 ? '库存冷却中' : '调整') }}</el-button>
          </div>
          <p class="field-hint">商家端只能按增减量改库存（单次 ±1000 以内），要精确改数找平台；数量只填正数，增减方向用 ＋/− 选</p>
          <p v-if="writeFeedbackText('stock')" class="field-hint save-feedback">{{ writeFeedbackText('stock') }}</p>
        </div>

        <div class="field-row" :class="{ 'field-error': errorKey === 'limitBuy' }">
          <label class="field-label" for="de-limit">限购</label>
          <el-input id="de-limit" v-model="form.limitBuy" class="field-input limit-input" type="number" placeholder="必填，1~20" />
        </div>

        <div class="field-row" :class="{ 'field-error': errorKey === 'emoji' }">
          <label class="field-label" for="de-emoji">表情</label>
          <el-input id="de-emoji" v-model="form.emoji" class="field-input" maxlength="50" placeholder="无图时 C 端显示的占位表情" />
        </div>

        <div class="field-row" :class="{ 'field-error': errorKey === 'bgColor' }">
          <label class="field-label" for="de-bg">背景色</label>
          <el-input id="de-bg" v-model="form.bgColor" class="field-input" maxlength="20" placeholder="如 #FFF1E6" />
          <span class="color-chip" :style="{ backgroundColor: safeColor }"></span>
        </div>

        <div class="field-row field-row-col" :class="{ 'field-error': errorKey === 'description' }">
          <label class="field-label" for="de-desc">描述</label>
          <el-input id="de-desc" v-model="form.description" class="field-input" type="textarea" :rows="4" maxlength="2000" placeholder="选填，2000 字以内" />
        </div>

        <!-- 标签：最多 5 个、每个 ≤12 字、去重、逗号拆分 -->
        <div class="field-row field-row-col">
          <span class="field-label">标签</span>
          <div v-if="tags.length > 0" class="tag-list">
            <span v-for="(t, i) in tags" :key="t + '_' + i" class="tag-chip" @click="removeTag(i)">
              <span class="tag-text">{{ t }}</span>
              <span class="tag-x">×</span>
            </span>
          </div>
          <div class="tag-row">
            <el-input v-model="tagInput" class="field-input tag-input" maxlength="12" placeholder="如 产地直发，回车或点添加" @keyup.enter="addTag" />
            <el-button class="btn-sub" :disabled="tags.length >= 5" @click="addTag">添加</el-button>
          </div>
          <p class="field-hint">最多 5 个，每个 12 字以内；点标签可删除</p>
        </div>

        <!-- 图片：上传出参取 path 入库，预览走 merchantFileUrl -->
        <div class="field-row field-row-col">
          <span class="field-label">商品图</span>
          <div class="img-box" :style="{ backgroundColor: safeColor }">
            <img
              v-if="previewImage && !imgFail"
              class="img-photo"
              :src="previewImage"
              alt=""
              @error="imgFail = true"
            />
            <span v-else-if="form.emoji" class="img-emoji">{{ form.emoji }}</span>
            <svg v-else class="img-placeholder" viewBox="0 0 24 24" width="32" height="32" stroke="currentColor" stroke-width="1.5" fill="none" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">
              <rect x="3" y="3" width="18" height="18" rx="2" ry="2"></rect>
              <circle cx="8.5" cy="8.5" r="1.5"></circle>
              <polyline points="21 15 16 10 5 21"></polyline>
            </svg>
          </div>
          <input ref="fileInput" type="file" accept="image/jpeg,image/png,image/webp" class="file-hidden" @change="onFilePicked" />
          <div class="img-btns">
            <el-button
              class="btn-sub"
              :class="{ 'soft-disabled': uploading || writeBlocked || leaving || writeGates.upload.seconds > 0 }"
              @click="chooseImage"
            >{{ uploading ? '上传中…' : (writeGates.upload.seconds > 0 ? '上传冷却中' : (image ? '换一张' : '选图上传')) }}</el-button>
            <button v-if="image" type="button" class="img-clear" @click="clearImage">移除图片</button>
          </div>
          <p v-if="image" class="img-path">入库值：{{ image }}</p>
          <p v-else class="field-hint">jpg/png/webp，5MB 以内；不传图则 C 端与本页都显示上面的表情占位</p>
          <p v-if="writeFeedbackText('upload')" class="field-hint save-feedback">{{ writeFeedbackText('upload') }}</p>
        </div>
      </div>

      <!-- 上下架卡（仅编辑态） -->
      <div v-if="isEdit" class="card sale-card">
        <div class="sale-row">
          <span class="field-label">在售状态</span>
          <el-tag :type="onSale === 1 ? 'success' : 'info'" size="small" effect="light">{{ onSale === 1 ? '在售' : '已下架' }}</el-tag>
          <el-button
            class="btn-sub"
            :class="{ 'soft-disabled': writeBlocked || busySale || onSale === 1 || writeGates.sale.seconds > 0 }"
            @click="changeOnSale(1)"
          >上架</el-button>
          <el-button
            class="btn-sub"
            :class="{ 'soft-disabled': writeBlocked || busySale || onSale === 0 || writeGates.sale.seconds > 0 }"
            @click="changeOnSale(0)"
          >下架</el-button>
        </div>
        <p class="field-hint">下架后该商品不能下单，同时已从推荐位撤出</p>
        <p v-if="writeFeedbackText('sale')" class="field-hint save-feedback">{{ writeFeedbackText('sale') }}</p>
      </div>

      <!-- 保存卡 -->
      <div class="card save-card">
        <el-button
          class="btn-main"
          type="primary"
          :class="{ 'soft-disabled': saving || writeBlocked || leaving || writeGates.save.seconds > 0 }"
          :loading="saving"
          @click="save()"
        >{{ saveText }}</el-button>
        <p v-if="writeBlocked" class="field-hint">当前账号不可保存商品（见顶部提示）</p>
        <p v-if="saveFeedbackText" class="field-hint save-feedback">{{ saveFeedbackText }}</p>
      </div>
    </template>
  </div>
</template>

<script setup>
// P12-3 第二批 商家网页版商品新增/编辑共用页（/dishes/new 与 /dishes/:id/edit）
// 口径：入库图取上传出参 path；编辑不提交 stock（只走增量）；校验文案照手机版；
// 快照对比无改动不发 PUT；四把写锁 save/upload/stock/sale 各自独立；未保存离开守卫。
import { computed, nextTick, onMounted, onUnmounted, reactive, ref, watch } from 'vue'
import { onBeforeRouteLeave, useRoute, useRouter } from 'vue-router'
import { ElMessage, ElMessageBox } from 'element-plus'
import {
  getMerchantDish,
  createMerchantDish,
  updateMerchantDish,
  adjustMerchantDishStock,
  setMerchantDishOnSale,
  uploadMerchantImage,
  getDishCategories,
  getMerchantMe,
  merchantStatusText,
  merchantFileUrl,
  retryAfterOf,
  coolingFullText,
  coolingLeadText
} from '../api'

const route = useRoute()
const router = useRouter()

const isEdit = route.name === 'dish-edit' && !!route.params.id
const dishId = isEdit ? String(route.params.id) : ''

// 写锁回落档：保存 / 上传 / 库存 / 上下架 四枚桶都是 60s 窗口；类目字典同档
const WRITE_GATE_FALLBACK_SECONDS = 60
const CATEGORY_RETRY_GAP_FALLBACK_MS = 60 * 1000

// 四把写锁的锁名（文案归因）
const COOLING_LOCK_LABEL = {
  save: '保存',
  upload: '图片上传',
  stock: '库存调整',
  sale: '上下架'
}
const COOLING_LABEL_CATEGORY = '类目'

// 背景色合法形态（预览与提交校验共用同一份正则）
const HEX_COLOR_RE = /^#([0-9a-fA-F]{3}|[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$/

const viewState = ref(isEdit ? 'loading' : 'ready')
const errorText = ref('')
const errorKey = ref('')
const leaving = ref(false)
let originalSnapshot = ''

const form = reactive({
  name: '',
  price: '',
  unit: '',
  category: '',
  // 新增态初值取 DB 列默认（stock DEFAULT 0 / limit_buy DEFAULT 5）
  stock: '0',
  limitBuy: '5',
  emoji: '',
  bgColor: '',
  description: ''
})
const tags = ref([])
const tagInput = ref('')
const image = ref('')
const imgFail = ref(false)
const uploading = ref(false)
const saving = ref(false)
const stockZeroNoticed = ref(false)
const stockInput = ref(null)
const fileInput = ref(null)

const currentStock = ref(null)
const stockDelta = ref('')
const stockSign = ref('plus')
const adjusting = ref(false)
const onSale = ref(1)
const isSeckill = ref(false)
const auditStatus = ref('')
const auditReason = ref('')
const busySale = ref(false)

const forbidden = ref(false)
const forbiddenMessage = ref('')
const merchant = ref(null)

const categories = ref([])
const categoriesError = ref('')
const categoriesDegraded = ref(false)
const categoriesRateLimited = ref(false)
const categoryRetryBackendSeconds = ref(0)
const categoryRetrySeconds = ref(0)
let categoryRetryUntil = 0
let categoryRetryGapMs = 0

// 四把写锁：retryAt 锚点（ms）+ seconds 派生读数 + feedback 常驻行
const writeGates = reactive({
  save: { retryAt: 0, seconds: 0, feedback: null },
  upload: { retryAt: 0, seconds: 0, feedback: null },
  stock: { retryAt: 0, seconds: 0, feedback: null },
  sale: { retryAt: 0, seconds: 0, feedback: null }
})
let writeGatesTimer = null

// 描红只是上一次校验记号：一改表单就撤掉
watch(form, () => { errorKey.value = '' }, { deep: true })

const categoryOptions = computed(() => {
  const list = categories.value.slice()
  if (form.category && !list.some((c) => c.code === form.category)) {
    list.push({ code: form.category, name: form.category })
  }
  return list
})

const categoriesHint = computed(() => {
  if (categoriesDegraded.value) {
    if (categoriesRateLimited.value) {
      return categoryRetryBackendSeconds.value > 0
        ? coolingFullText(COOLING_LABEL_CATEGORY, categoryRetrySeconds.value)
        : coolingLeadText(COOLING_LABEL_CATEGORY)
    }
    return '类目字典暂不可用，当前为内置分类，点击重试'
  }
  return categoriesError.value ? '类目字典加载失败：' + categoriesError.value + '，点击重试' : ''
})

const previewImage = computed(() => merchantFileUrl(image.value))
const safeColor = computed(() => {
  const c = (form.bgColor || '').trim()
  return HEX_COLOR_RE.test(c) ? c : 'var(--mw-card-soft)'
})

const lockedByStatus = computed(() => !!(merchant.value && merchant.value.status && merchant.value.status !== 'active'))
const writeBlocked = computed(() => forbidden.value || lockedByStatus.value)
const blockReason = computed(() => {
  if (forbidden.value) return forbiddenMessage.value || '无权限访问'
  return '商家当前状态为 ' + merchantStatusText((merchant.value && merchant.value.status) || '未知') + '，非正常营业时不能新增或修改商品'
})

const saveText = computed(() => {
  if (saving.value) return '保存中…'
  if (writeBlocked.value) return '当前账号不可保存'
  if (writeGates.save.seconds > 0) return '保存冷却中'
  return isEdit ? '保存修改' : '新增商品'
})

const saveFeedbackText = computed(() => writeFeedbackText('save'))

// ==================== 写锁（锚点 + 派生读数） ====================
function writeGateRemaining(key) {
  const at = writeGates[key].retryAt
  if (!(at > 0)) return 0
  return Math.max(0, Math.ceil((at - Date.now()) / 1000))
}
function startWriteGate(key, err) {
  writeGates[key].retryAt = Date.now() + retryAfterOf(err, WRITE_GATE_FALLBACK_SECONDS) * 1000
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
  if (categoryRetryUntil > 0) {
    categoryRetrySeconds.value = Math.max(0, Math.ceil((categoryRetryUntil - Date.now()) / 1000))
    if (categoryRetrySeconds.value > 0) live++
  }
  if (!live) stopWriteGatesTimer()
}
function stopWriteGatesTimer() {
  if (writeGatesTimer) { clearInterval(writeGatesTimer); writeGatesTimer = null }
}
function stopWriteGate(key) {
  writeGates[key].retryAt = 0
  writeGates[key].seconds = 0
  if (!writeGateAnyLive()) stopWriteGatesTimer()
}
function writeGateAnyLive() {
  return Object.keys(writeGates).some((k) => writeGates[k].retryAt > Date.now())
}
function setWriteFeedback(key, tone, text) {
  writeGates[key].feedback = { tone, text }
  ElMessage(text)
}
function writeFeedbackText(key) {
  const g = writeGates[key]
  if (!g.feedback) return ''
  if (g.feedback.tone === 'cooling') {
    return g.seconds > 0 ? coolingFullText(COOLING_LOCK_LABEL[key], g.seconds) : g.feedback.text
  }
  return g.feedback.text
}

// ==================== 数据加载 ====================
async function syncMerchantSnapshot() {
  try {
    const res = await getMerchantMe()
    const me = (res && res.data) || null
    if (me && me.role === 'merchant') merchant.value = me
  } catch (e) {
    // 快照拉不到维持原值，不挡表单
  }
}

function categoryBackendSeconds(res) {
  const n = Number(res && res.degradedRetryAfterSeconds)
  return Number.isFinite(n) && n > 0 ? Math.ceil(n) : 0
}
function categoryRetryGapMsOf(res) {
  const n = categoryBackendSeconds(res)
  return n > 0 ? n * 1000 : CATEGORY_RETRY_GAP_FALLBACK_MS
}

async function loadCategories() {
  try {
    const res = await getDishCategories()
    const list = (res && Array.isArray(res.data)) ? res.data : []
    categories.value = list
      .map((d) => ({ code: String((d && d.definition) || '').replace(/^code:/, '').trim(), name: (d && d.word) || '' }))
      .filter((c) => c.code)
    categoriesDegraded.value = !!(res && res.degraded)
    categoriesRateLimited.value = !!(res && res.degraded && res.degradedReason === 'rate-limited')
    if (res && res.degraded) {
      categoryRetryBackendSeconds.value = categoryBackendSeconds(res)
      categoryRetrySeconds.value = categoryRetryBackendSeconds.value
      categoryRetryGapMs = categoryRetryGapMsOf(res)
    }
    if (categoriesRateLimited.value) {
      categoryRetryUntil = Date.now() + (categoryRetryGapMs || CATEGORY_RETRY_GAP_FALLBACK_MS)
      if (!writeGatesTimer) writeGatesTimer = setInterval(tickWriteGates, 1000)
    } else {
      // 本次不是限流态：清掉残留的类目冷却锚点（真源恢复后不该继续拦重试）
      categoryRetryUntil = 0
      categoryRetrySeconds.value = 0
    }
    categoriesError.value = ''
  } catch (e) {
    categoriesDegraded.value = false
    categoriesRateLimited.value = false
    categoriesError.value = (e && e.message) || '未知错误'
  }
}

function retryCategories() {
  const now = Date.now()
  if (categoryRetryUntil && now < categoryRetryUntil) {
    ElMessage(coolingLeadText(COOLING_LABEL_CATEGORY))
    return
  }
  categoryRetryUntil = now + (categoryRetryGapMs || CATEGORY_RETRY_GAP_FALLBACK_MS)
  loadCategories()
}

async function loadDish() {
  if (!isEdit) return
  viewState.value = 'loading'
  try {
    const res = await getMerchantDish(dishId)
    const d = (res && res.data) || null
    if (!d) {
      toastThenBack('商品不存在')
      return
    }
    fillForm(d)
    viewState.value = 'ready'
  } catch (e) {
    if (e && e.code === 401) {
      viewState.value = 'loading'
      return
    }
    if (e && e.code === 404) {
      toastThenBack((e && e.message) || '商品不存在')
      return
    }
    if (e && e.code === 403) {
      forbidden.value = true
      forbiddenMessage.value = (typeof e.message === 'string' ? e.message : '').trim()
    }
    errorText.value = (e && e.message) || ''
    viewState.value = 'error'
  }
}

function fillForm(d) {
  errorKey.value = ''
  form.name = d.name == null ? '' : String(d.name)
  form.price = d.price == null ? '' : String(d.price)
  form.unit = d.unit == null ? '' : String(d.unit)
  form.category = d.category == null ? '' : String(d.category)
  form.emoji = d.emoji == null ? '' : String(d.emoji)
  form.bgColor = d.bgColor == null ? '' : String(d.bgColor)
  form.description = d.description == null ? '' : String(d.description)
  currentStock.value = d.stock == null ? null : Number(d.stock)
  form.limitBuy = d.limitBuy == null ? '5' : String(d.limitBuy)
  tags.value = Array.isArray(d.tags) ? d.tags.slice() : []
  image.value = typeof d.image === 'string' ? d.image : ''
  imgFail.value = false
  onSale.value = Number(d.onSale) === 1 ? 1 : 0
  isSeckill.value = Number(d.seckill) === 1
  auditStatus.value = d.auditStatus || ''
  auditReason.value = d.auditReason || ''
  // 进页面时的提交形态快照（与 buildPayload 同形）供无改动判断
  originalSnapshot = snapshotPayload()
}

// ==================== 跳转 / 离开 ====================
function goBackToList() {
  router.push('/dishes')
}
function toastThenBack(title) {
  leaving.value = true
  ElMessage(title)
  goBackToList()
}
function leaveToList() {
  router.push('/dishes')
}

function isDirty() {
  if (!originalSnapshot) return false
  return snapshotPayload() !== originalSnapshot
}

// 未保存离开守卫：路由内跳转 + 浏览器关闭/刷新
onBeforeRouteLeave(() => {
  if (leaving.value) return true
  if (!isDirty()) return true
  return new Promise((resolve) => {
    ElMessageBox.confirm('本页有未保存的修改，现在离开即丢弃。', '还有未保存的改动', {
      type: 'warning',
      confirmButtonText: '留下继续改',
      cancelButtonText: '丢弃并离开',
      closeOnClickModal: false,
      distinguishCancelAndClose: true,
      customClass: 'mw-confirm'
    }).then(() => resolve(false)).catch((action) => {
      // 只有明确点「丢弃并离开」（cancel）才放行；关闭/Esc 一律留下
      resolve(action === 'cancel')
    })
  })
})

function onBeforeUnload(e) {
  if (leaving.value || !isDirty()) return
  e.preventDefault()
  e.returnValue = ''
}

// ==================== 表单交互 ====================
function setStockSign(sign) {
  stockSign.value = sign === 'minus' ? 'minus' : 'plus'
}

function addTag() {
  const raw = (tagInput.value || '').trim()
  if (!raw) {
    ElMessage('请先写个标签')
    return
  }
  const parts = raw.split(',')
  const next = tags.value.slice()
  let reason = ''
  for (let i = 0; i < parts.length; i++) {
    const t = (parts[i] || '').trim()
    if (!t) continue
    if (t.length > 12) { reason = '单个标签不能超过 12 个字'; break }
    if (next.indexOf(t) !== -1) { if (!reason) reason = '这个标签已经加过了'; continue }
    if (next.length >= 5) { reason = '标签最多 5 个'; break }
    next.push(t)
  }
  const changed = next.length !== tags.value.length
  if (changed) {
    tags.value = next
    tagInput.value = ''
  }
  if (reason) ElMessage(reason)
}

function removeTag(i) {
  tags.value = tags.value.filter((_, idx) => idx !== i)
}

// ==================== 图片 ====================
function chooseImage() {
  if (uploading.value || leaving.value) return
  if (writeBlocked.value) {
    ElMessage('当前账号不可保存商品（见顶部提示）')
    return
  }
  const gateLeft = writeGateRemaining('upload')
  if (gateLeft > 0) {
    ElMessage(coolingFullText(COOLING_LOCK_LABEL.upload, gateLeft))
    return
  }
  if (fileInput.value) fileInput.value.click()
}

function onFilePicked(e) {
  const files = (e && e.target && e.target.files) || []
  const file = files[0]
  if (file) uploadImage(file)
  // 清空选择，允许同一文件再次触发 change
  if (e && e.target) e.target.value = ''
}

async function uploadImage(file) {
  if (uploading.value || leaving.value) return
  uploading.value = true
  writeGates.upload.feedback = null
  try {
    const res = await uploadMerchantImage(file)
    const data = (res && res.data) || null
    const path = data && typeof data.path === 'string' ? data.path : ''
    if (!path) {
      setWriteFeedback('upload', 'err', '上传返回异常，请重试')
      return
    }
    image.value = path
    imgFail.value = false
    ElMessage('图片已上传，保存后生效')
  } catch (e) {
    if (e && e.code === 403) {
      forbidden.value = true
      forbiddenMessage.value = (typeof e.message === 'string' ? e.message : '').trim()
      return
    }
    if (e && e.code === 429) {
      startWriteGate('upload', e)
      writeGates.upload.feedback = { tone: 'cooling', text: coolingLeadText(COOLING_LOCK_LABEL.upload) }
      ElMessage(coolingFullText(COOLING_LOCK_LABEL.upload, writeGateRemaining('upload')))
      return
    }
    if (e && e.code !== 401) setWriteFeedback('upload', 'err', (e && e.message) || '上传失败')
  } finally {
    uploading.value = false
  }
}

function clearImage() {
  image.value = ''
  imgFail.value = false
}

// ==================== 库存增量（编辑态） ====================
async function adjustStock() {
  if (adjusting.value || leaving.value) return
  if (writeBlocked.value) {
    ElMessage('当前账号不可保存商品（见顶部提示）')
    return
  }
  const gateLeft = writeGateRemaining('stock')
  if (gateLeft > 0) {
    ElMessage(coolingFullText(COOLING_LOCK_LABEL.stock, gateLeft))
    return
  }
  const typed = Number(stockDelta.value)
  if (String(stockDelta.value || '').trim() !== '' && typed < 0) {
    ElMessage('数量只填正数，增减方向用 ＋/− 选')
    return
  }
  const n = Math.abs(typed)
  if (!stockDelta.value || !Number.isInteger(n) || n <= 0) {
    ElMessage('请填写要调整的库存数量（正整数）')
    return
  }
  if (n > 1000) {
    ElMessage('单次库存调整不能超过 ±1000')
    return
  }
  const delta = stockSign.value === 'minus' ? -n : n
  adjusting.value = true
  writeGates.stock.feedback = null
  try {
    const res = await adjustMerchantDishStock(dishId, delta)
    currentStock.value = Number(res && res.data)
    stockDelta.value = ''
    ElMessage((res && res.message) || '库存已更新')
  } catch (e) {
    if (e && e.code === 403) {
      forbidden.value = true
      forbiddenMessage.value = (typeof e.message === 'string' ? e.message : '').trim()
      return
    }
    if (e && e.code === 404) {
      toastThenBack((e && e.message) || '商品不存在')
      return
    }
    if (e && e.code === 429) {
      startWriteGate('stock', e)
      writeGates.stock.feedback = { tone: 'cooling', text: coolingLeadText(COOLING_LOCK_LABEL.stock) }
      ElMessage(coolingFullText(COOLING_LOCK_LABEL.stock, writeGateRemaining('stock')))
      return
    }
    if (e && e.code !== 401) setWriteFeedback('stock', 'err', (e && e.message) || '库存调整失败')
  } finally {
    adjusting.value = false
  }
}

// ==================== 上下架（编辑态） ====================
async function changeOnSale(target) {
  if (busySale.value || leaving.value) return
  if (writeBlocked.value) {
    ElMessage('当前账号不可保存商品（见顶部提示）')
    return
  }
  if (onSale.value === Number(target)) return
  const gateLeft = writeGateRemaining('sale')
  if (gateLeft > 0) {
    ElMessage(coolingFullText(COOLING_LOCK_LABEL.sale, gateLeft))
    return
  }
  if (Number(target) === 0) {
    const ok = await confirmOffSale()
    if (!ok) return
  }
  busySale.value = true
  writeGates.sale.feedback = null
  try {
    const res = await setMerchantDishOnSale(dishId, target)
    onSale.value = Number(target)
    ElMessage((res && res.message) || '商品状态已更新')
  } catch (e) {
    if (e && e.code === 403) {
      forbidden.value = true
      forbiddenMessage.value = (typeof e.message === 'string' ? e.message : '').trim()
      return
    }
    if (e && e.code === 404) {
      toastThenBack((e && e.message) || '商品不存在')
      return
    }
    if (e && e.code === 429) {
      startWriteGate('sale', e)
      writeGates.sale.feedback = { tone: 'cooling', text: coolingLeadText(COOLING_LOCK_LABEL.sale) }
      ElMessage(coolingFullText(COOLING_LOCK_LABEL.sale, writeGateRemaining('sale')))
      return
    }
    if (e && e.code !== 401) setWriteFeedback('sale', 'err', (e && e.message) || '操作失败')
  } finally {
    busySale.value = false
  }
}

function confirmOffSale() {
  return new Promise((resolve) => {
    ElMessageBox.confirm('下架后顾客仍能搜到、看到本商品，但下单会被拦；首页推荐与秒杀位立即不再展示。已下单的订单不受影响。确定下架？', '下架商品', {
      type: 'warning',
      confirmButtonText: '确认下架',
      cancelButtonText: '不下架',
      closeOnClickModal: false,
      distinguishCancelAndClose: true,
      customClass: 'mw-confirm'
    }).then(() => resolve(true)).catch(() => resolve(false))
  })
}

// ==================== 校验 / 提交 ====================
function validate() {
  const fail = (msg, key) => ({ msg, key })
  const name = (form.name || '').trim()
  if (!name) return fail('请填写商品名称', 'name')
  if (name.length > 100) return fail('商品名称不能超过 100 个字', 'name')
  const price = String(form.price || '').trim()
  if (!price) return fail('请填写商品价格', 'price')
  if (!/^\d+(\.\d{1,2})?$/.test(price)) return fail('价格请填数字，最多两位小数（如 8.88）', 'price')
  if (!/^\d{1,6}(\.\d{1,2})?$/.test(price)) return fail('价格最多 6 位整数、2 位小数', 'price')
  if (!(Number(price) > 0)) return fail('价格必须大于 0', 'price')
  if (!form.category) return fail('请选择商品分类', 'category')
  const unit = (form.unit || '').trim()
  if (!unit) return fail('请填写商品单位（如 斤/盒/份）', 'unit')
  if (unit.length > 20) return fail('单位不能超过 20 个字', 'unit')
  if (!isEdit) {
    const stock = String(form.stock || '').trim()
    if (stock === '' || !/^\d+$/.test(stock)) return fail('请填写库存数量（0~99999 的整数）', 'stock')
    if (Number(stock) > 99999) return fail('库存不能超过 99999', 'stock')
  }
  const limitBuy = String(form.limitBuy || '').trim()
  if (!/^\d+$/.test(limitBuy)) return fail('请填写限购数量（1~20 的整数）', 'limitBuy')
  if (Number(limitBuy) < 1 || Number(limitBuy) > 20) return fail('限购数量要在 1~20 之间', 'limitBuy')
  if ((form.description || '').length > 2000) return fail('描述不能超过 2000 个字', 'description')
  if ((form.emoji || '').length > 50) return fail('表情符号过长（50 字以内）', 'emoji')
  const bgColor = (form.bgColor || '').trim()
  if (bgColor.length > 20) return fail('背景色值过长（20 字以内）', 'bgColor')
  if (bgColor && !HEX_COLOR_RE.test(bgColor)) return fail('背景色请用 #RRGGBB 形式，如 #FFF1E6', 'bgColor')
  return null
}

// 提交 payload：秒杀件删 price；编辑不带 stock；选填空串照发
function buildPayload() {
  const p = {
    name: (form.name || '').trim(),
    price: Number(form.price),
    unit: (form.unit || '').trim(),
    category: form.category,
    image: image.value,
    description: form.description || '',
    emoji: form.emoji || '',
    bgColor: form.bgColor || '',
    limitBuy: Number(form.limitBuy),
    tags: tags.value.slice()
  }
  if (isSeckill.value) delete p.price
  if (!isEdit) p.stock = Number(form.stock)
  return p
}

// 提交形态快照（与 buildPayload 同形，数字/数组统一字符串化，避免 8 与 '8' 误判）
function snapshotPayload() {
  const p = buildPayload()
  const keys = Object.keys(p).sort()
  const norm = {}
  keys.forEach((k) => {
    const v = p[k]
    norm[k] = Array.isArray(v) ? v.join('\u0001') : (v === null || v === undefined ? '' : String(v))
  })
  return JSON.stringify(norm)
}

function focusField(key) {
  if (!key) return
  errorKey.value = key
  // 等描红类落到 DOM 后再滚（否则查到的还是上一栏）
  nextTick(() => {
    try {
      const el = document.querySelector('.page .field-error')
      if (el && el.scrollIntoView) el.scrollIntoView({ behavior: 'smooth', block: 'center' })
    } catch (e) {
      // 定位失败不影响已给出的 toast
    }
  })
}

// 库存为 0 确认（仅新增；只确认一次）
function confirmZeroStock() {
  return new Promise((resolve) => {
    ElMessageBox.confirm('库存为 0，商品会在 C 端显示但无法下单，建议先填库存', '库存为 0', {
      type: 'warning',
      confirmButtonText: '仍要新增',
      cancelButtonText: '去填库存',
      closeOnClickModal: false,
      distinguishCancelAndClose: true,
      customClass: 'mw-confirm'
    }).then(() => resolve(true)).catch(() => resolve(false))
  })
}

async function save(skipZeroStockNotice) {
  if (writeBlocked.value) {
    ElMessage('当前账号不可保存商品（见顶部提示）')
    return
  }
  const gateLeft = writeGateRemaining('save')
  if (gateLeft > 0) {
    ElMessage(coolingFullText(COOLING_LOCK_LABEL.save, gateLeft))
    return
  }
  if (saving.value || leaving.value) return
  const ret = validate()
  if (ret) {
    ElMessage(ret.msg)
    focusField(ret.key)
    return
  }
  errorKey.value = ''
  if (skipZeroStockNotice !== true && !isEdit && Number(form.stock) === 0 && !stockZeroNoticed.value) {
    const ok = await confirmZeroStock()
    if (ok) {
      stockZeroNoticed.value = true
      save(true)
      return
    }
    // 点「去填库存」/关闭：不消耗这一问，聚焦库存栏
    focusField('stock')
    return
  }
  if (isEdit) {
    if (originalSnapshot && snapshotPayload() === originalSnapshot) {
      toastThenBack('没有需要保存的修改')
      return
    }
  }
  saving.value = true
  writeGates.save.feedback = null
  const payload = buildPayload()
  try {
    const res = isEdit
      ? await updateMerchantDish(dishId, payload)
      : await createMerchantDish(payload)
    // 保存成功：置离开总闸避免未保存守卫拦人；toast 后回列表（列表重拉；新增回来清筛选）
    leaving.value = true
    ElMessage((res && res.message) || '已保存')
    goBackToList()
  } catch (e) {
    if (e && e.code === 403) {
      forbidden.value = true
      forbiddenMessage.value = (typeof e.message === 'string' ? e.message : '').trim()
      return
    }
    if (e && e.code === 404) {
      toastThenBack((e && e.message) || '商品不存在')
      return
    }
    if (e && e.code === 429) {
      startWriteGate('save', e)
      writeGates.save.feedback = { tone: 'cooling', text: coolingLeadText(COOLING_LOCK_LABEL.save) }
      ElMessage(coolingFullText(COOLING_LOCK_LABEL.save, writeGateRemaining('save')))
      return
    }
    if (e && e.code !== 401) setWriteFeedback('save', 'err', (e && e.message) || '保存失败，请稍后重试')
  } finally {
    saving.value = false
  }
}

onMounted(async () => {
  window.addEventListener('beforeunload', onBeforeUnload)
  // 新增态立即建基线（表单初始值同步可得，避免 /me 慢回时改过表单却被算进基线）
  if (!isEdit) originalSnapshot = snapshotPayload()
  await syncMerchantSnapshot()
  if (isEdit) await loadDish()
  loadCategories()
})

onUnmounted(() => {
  window.removeEventListener('beforeunload', onBeforeUnload)
  stopWriteGatesTimer()
  Object.keys(writeGates).forEach((k) => {
    writeGates[k].retryAt = 0
    writeGates[k].seconds = 0
    writeGates[k].feedback = null
  })
  categoryRetryUntil = 0
  categoryRetryGapMs = 0
})
</script>

<style scoped>
/* P12-3 第二批商品编辑页样式：色值全走 --mw-* / --el-* 变量，双主题随变量换肤 */
.back-btn {
  margin-left: auto;
}
.block-card {
  position: sticky;
  top: 0;
  z-index: 20;
  margin-top: 14px;
  padding: 12px 16px;
  border-radius: 12px;
  background: var(--mw-danger-bg);
  border: 1px solid var(--mw-danger-border);
  font-size: 13px;
  font-weight: 600;
  color: var(--mw-danger-text);
  line-height: 1.6;
}
.audit-reject-card {
  margin-top: 14px;
  padding: 14px 16px;
  border-radius: 14px;
  display: flex;
  flex-direction: column;
  gap: 4px;
  background: var(--mw-warn-bg);
  border: 1px solid var(--mw-warn-border);
}
.audit-reject-title {
  font-size: 14px;
  font-weight: 600;
  color: var(--mw-warn-text);
  line-height: 1.6;
}
.audit-reject-reason {
  font-size: 13px;
  color: var(--mw-danger-text);
  line-height: 1.6;
}
.audit-reject-hint {
  font-size: 12px;
  color: var(--el-text-color-regular);
  line-height: 1.6;
}
.card {
  background: var(--mw-card);
  border: 1px solid var(--mw-border);
  border-radius: 14px;
  padding: 6px 18px 18px;
  margin-top: 14px;
}
.form-card {
  padding-top: 4px;
}
.field-row {
  display: flex;
  align-items: center;
  gap: 12px;
  padding: 12px 0;
  border-bottom: 1px solid var(--mw-border);
}
.field-row-wrap {
  flex-wrap: wrap;
}
.field-row-col {
  flex-direction: column;
  align-items: flex-start;
  gap: 8px;
}
.field-label {
  width: 88px;
  flex-shrink: 0;
  font-size: 14px;
  color: var(--el-text-color-primary);
  line-height: 1.4;
}
.field-row-col .field-label {
  width: auto;
  font-weight: 600;
}
.field-input {
  flex: 1;
  min-width: 0;
}
.field-suffix {
  flex-shrink: 0;
  font-size: 13px;
  color: var(--el-text-color-secondary);
}
.price-wrap {
  flex: 1;
  min-width: 0;
  display: flex;
  align-items: center;
  gap: 8px;
}
.price-wrap .el-input {
  flex: 1;
  min-width: 0;
}
.limit-input {
  flex: 0 0 160px;
}
.field-hint {
  margin: 6px 0 0;
  font-size: 12px;
  color: var(--el-text-color-secondary);
  line-height: 1.5;
}
.field-hint-warn {
  color: var(--el-color-danger);
  cursor: pointer;
}
.field-error {
  box-shadow: inset 0 0 0 2px var(--el-color-danger);
  border-radius: 10px;
  background: var(--mw-danger-bg);
  padding-left: 8px;
  padding-right: 8px;
}
.stock-now {
  font-size: 13px;
  color: var(--el-text-color-regular);
  min-width: 80px;
}
.sign-btns {
  display: flex;
  gap: 6px;
  flex-shrink: 0;
}
.sign-btn {
  width: 32px;
  height: 32px;
  border-radius: 8px;
  border: 1px solid var(--mw-border);
  background: var(--mw-card-soft);
  color: var(--el-text-color-regular);
  font-size: 16px;
  line-height: 1;
  cursor: pointer;
}
.sign-btn.active {
  color: var(--el-color-primary);
  border-color: var(--el-color-primary);
  background: var(--mw-active-bg);
  font-weight: 700;
}
.stock-sign-echo {
  flex-shrink: 0;
  font-size: 16px;
  font-weight: 700;
  color: var(--el-color-primary);
  min-width: 16px;
  text-align: center;
}
.stock-input {
  flex: 0 0 140px;
}
.btn-sub {
  flex-shrink: 0;
}
.soft-disabled {
  opacity: 0.6;
}
.tag-list {
  display: flex;
  flex-wrap: wrap;
  gap: 8px;
}
.tag-chip {
  display: inline-flex;
  align-items: center;
  gap: 4px;
  padding: 3px 10px;
  border-radius: 999px;
  background: var(--mw-active-bg);
  border: 1px solid var(--mw-ok-border);
  cursor: pointer;
}
.tag-text {
  font-size: 12px;
  color: var(--el-color-primary);
  line-height: 1.5;
}
.tag-x {
  font-size: 13px;
  color: var(--el-color-primary);
  line-height: 1.2;
}
.tag-row {
  display: flex;
  align-items: center;
  gap: 8px;
  width: 100%;
}
.tag-input {
  flex: 1;
}
.img-box {
  width: 132px;
  height: 132px;
  border-radius: 12px;
  overflow: hidden;
  border: 1px solid var(--mw-border);
  display: flex;
  align-items: center;
  justify-content: center;
  color: var(--el-text-color-placeholder);
}
.img-photo {
  width: 132px;
  height: 132px;
  object-fit: cover;
  display: block;
}
.img-emoji {
  font-size: 44px;
  line-height: 1;
}
.img-placeholder {
  display: block;
}
.file-hidden {
  display: none;
}
.img-btns {
  display: flex;
  align-items: center;
  gap: 14px;
}
.img-clear {
  border: 0;
  background: transparent;
  padding: 0;
  font-size: 13px;
  color: var(--el-text-color-secondary);
  text-decoration: underline;
  cursor: pointer;
}
.img-path {
  margin: 0;
  font-size: 12px;
  color: var(--el-text-color-secondary);
  line-height: 1.5;
  word-break: break-all;
}
.color-chip {
  width: 28px;
  height: 28px;
  flex-shrink: 0;
  border-radius: 8px;
  border: 1px solid var(--mw-border);
}
.sale-card {
  padding-top: 14px;
}
.sale-row {
  display: flex;
  align-items: center;
  gap: 10px;
  flex-wrap: wrap;
}
.sale-row .field-label {
  width: auto;
}
.save-card {
  display: flex;
  flex-direction: column;
  gap: 8px;
  padding-top: 16px;
}
.btn-main {
  align-self: flex-start;
  min-width: 132px;
}
.save-feedback {
  color: var(--el-color-danger);
  font-weight: 600;
}
.state-box {
  margin-top: 14px;
}
.error-actions {
  margin-top: 14px;
  display: flex;
  justify-content: center;
  gap: 8px;
}
.price-seckill-hint {
  margin-top: -4px;
  padding-left: 100px;
}
</style>

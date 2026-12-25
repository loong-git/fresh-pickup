<template>
  <div class="page">
    <div class="page-head">
      <h2 class="page-title">评价管理</h2>
      <el-tag type="warning" effect="light" size="small">本页会改数据（回复）</el-tag>
    </div>

    <!-- P12-3 第五批 口径说明卡（两行逐字照手机版） -->
    <div class="card caliber-card">
      <div class="caliber-title">评价管理</div>
      <div class="caliber-line">列表为本人菜品的全部评价（含待审核），回复后顾客在商品页可见</div>
      <div class="caliber-line">每条评价可回复一次：再次回复将覆盖上一条，仅保留最新回复</div>
    </div>

    <!-- P12-3 第五批 五态：loading / empty / forbidden / error / ready -->
    <div v-if="viewState === 'loading'" class="state-box">
      <div class="state-title">正在加载评价…</div>
      <div class="state-desc">评价读取中，请稍候</div>
    </div>

    <!-- 403 引导态：确定性失败，出口是回工作台确认账号状态 -->
    <div v-else-if="viewState === 'forbidden'" class="state-box">
      <div class="state-title">暂无权限查看评价</div>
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
        <el-button v-if="errorRetryable && !retryLock" size="small" type="primary" @click="loadReviews(true)">点击重试</el-button>
        <el-button v-else-if="errorRetryable" size="small" disabled>{{ retryPillText }}</el-button>
        <el-button v-if="!errorRetryable" size="small" @click="goWorkspace">回工作台</el-button>
      </div>
    </div>

    <!-- 空态：成功且确认为空才许说「还没有评价」 -->
    <div v-else-if="viewState === 'empty'" class="state-box empty-box">
      <div class="state-title">还没有评价；顾客评价自己菜品的商品后会展示在这里</div>
    </div>

    <template v-else>
      <div class="list-card">
        <div v-for="r in reviews" :key="rowKeyOf(r)" class="review-item">
          <!-- 行 1：菜品名 + 待审核角标（只认 pending 一枚已知值） -->
          <div class="review-head">
            <span class="review-dish">{{ (r && r.dishName) || '未命名商品' }}</span>
            <el-tag v-if="r && r.auditStatus === 'pending'" size="small" type="warning" effect="light">待审核</el-tag>
          </div>

          <!-- 行 2：星级（clampRating 截断 [1,5]）+ createTime 原样 -->
          <div class="review-meta">
            <span class="review-stars" aria-hidden="true">
              <span
                v-for="s in 5"
                :key="s"
                class="star"
                :class="{ 'star-active': s <= clampRating(r && r.rating) }"
              >★</span>
            </span>
            <span class="review-time">{{ (r && r.createTime) || '--' }}</span>
          </div>

          <!-- 行 3：评价内容原样 -->
          <div class="review-content">{{ r && r.content }}</div>

          <!-- 行 4：评价图网格（失败那格隐藏；点击 el-image 大图预览） -->
          <div v-if="reviewImages(r).length" class="review-imgs">
            <el-image
              v-for="(url, index) in reviewImages(r)"
              v-show="!imgFailed(keyOfImg(r, index))"
              :key="keyOfImg(r, url, index)"
              class="review-img"
              :src="url"
              :preview-src-list="reviewImages(r)"
              :initial-index="index"
              fit="cover"
              preview-teleported
              @error="onImgFail(keyOfImg(r, index))"
            />
          </div>

          <!-- 行 5：回复气泡（有 replyContent 才渲染） -->
          <div v-if="r && r.replyContent" class="reply-bubble">
            <div class="reply-head">
              <span class="reply-name">{{ r.replyer || '商家回复' }}</span>
              <span class="reply-time">{{ r.replyTime || '' }}</span>
            </div>
            <div class="reply-content">{{ r.replyContent }}</div>
          </div>

          <!-- 行 6：回复按钮仅 auditStatus == null 才显示（待审不可回） -->
          <div v-if="r && r.auditStatus == null" class="reply-actions">
            <el-button
              size="small"
              plain
              type="primary"
              :class="{ 'soft-disabled': replyingId === r.id }"
              @click="openReply(r)"
            >{{ r.replyContent ? '修改回复' : '回复' }}</el-button>
          </div>
        </div>
      </div>

      <!-- 分页：page/size/total 取后端回显；换页不闪整页 loading -->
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
    </template>

    <!-- P12-3 第五批 回复弹窗：close-on-click-modal=false，提交中不可关 -->
    <el-dialog
      v-model="replyOpen"
      :title="replyDialogTitle"
      width="600px"
      :close-on-click-modal="false"
      :before-close="onReplyBeforeClose"
    >
      <div class="reply-input-zone">
        <el-input
          v-model="replyContent"
          type="textarea"
          :rows="5"
          maxlength="500"
          show-word-limit
          :placeholder="replyPlaceholder"
          resize="none"
        />
        <div class="char-count">{{ replyContent.length }}/500</div>
      </div>
      <template #footer>
        <div class="reply-sheet-actions">
          <el-button :disabled="replySubmitting" @click="cancelReply">取消</el-button>
          <el-button
            type="primary"
            :disabled="replySubmitting || !replyContent.trim()"
            @click="submitReply"
          >{{ replySubmitting ? '提交回复（提交中…）' : '提交回复' }}</el-button>
        </div>
      </template>
    </el-dialog>
  </div>
</template>

<script setup>
// P12-3 第五批 商家网页版评价管理（/reviews）：GET /api/merchant/reviews 分页列表 +
// POST /api/merchant/reviews/{id}/reply 回复（一评一回，重复回复覆盖上一条）。
// 五态互斥 loading | empty | ready | forbidden | error；429 读锁 retryLock（label「评价」）。
// 回复失败照手机版：toast 后端原文，不设独立冷却锁（429 当普通失败提示）。
import { computed, onMounted, onUnmounted, ref } from 'vue'
import { useRouter } from 'vue-router'
import { ElMessage } from 'element-plus'
import {
  getMerchantReviews,
  replyMerchantReview,
  resolveFileUrl,
  retryAfterOf,
  coolingFullText,
  coolingLeadText,
  cooldownPillText
} from '../api'

const router = useRouter()

// 429 冷却回落档：列表读端点限流窗口 60 秒
const RETRY_COOLING_SECONDS = 60
const COOLING_LOCK_LABEL = '评价'

const reviews = ref([])
const page = ref(1)
const size = ref(20)
const total = ref(0)

const viewState = ref('loading')
const errorText = ref('')
const errorCode = ref(0)
const forbiddenMessage = ref('')

// 429 读锁（真值存墙上时钟锚点，retryLock 为每秒派生的剩余秒数）
const retryLock = ref(0)
let retryLockUntil = 0
let retryLockTimer = null

// 回复弹窗态
const replyOpen = ref(false)
const replyTarget = ref(null)
const replyContent = ref('')
const replySubmitting = ref(false)
const replyingId = ref(null)

// 评价图失败记录（key = 行 id + 图片下标）
const imgFail = ref({})

let loadingList = false
let reloadQueued = false
let sizeJustChanged = false

// 四路错误文案分流（429 走冷却文案族）
const errorLeadText = computed(() => {
  if (errorCode.value === 429) return coolingLeadText(COOLING_LOCK_LABEL)
  if (errorCode.value === 404) return errorText.value
  if (errorCode.value === 500) return '评价加载失败，服务端处理出错，稍后重试'
  if (errorCode.value <= 0) return '评价加载失败，请检查网络后重试'
  return '评价加载失败，请稍后重试'
})
const errorRetryable = computed(() => errorCode.value !== 403 && errorCode.value !== 404)
const retryPillText = computed(() => cooldownPillText(retryLock.value))

const replyDialogTitle = computed(() => {
  const r = replyTarget.value
  return (r && r.replyContent) ? '修改回复' : '回复评价'
})
// 有旧回复时提示覆盖语义，避免商家不知道「再提一次会覆盖」
const replyPlaceholder = computed(() => {
  const r = replyTarget.value
  return (r && r.replyContent) ? '已有一条回复，提交将覆盖上一条…' : '写下对这条评价的回复…'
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

// ==================== 数据加载 ====================
function condKey() {
  return page.value + '|' + size.value
}

async function loadReviews(resetView) {
  if (loadingList) {
    reloadQueued = true
    return
  }
  loadingList = true
  const reqKey = condKey()
  if (resetView || (viewState.value !== 'ready' && viewState.value !== 'empty')) viewState.value = 'loading'
  try {
    const res = await getMerchantReviews({ page: page.value, size: size.value })
    // 回包晚于换页/换档位：整批丢弃，按最新条件重发
    if (condKey() !== reqKey) {
      reloadQueued = true
      return
    }
    const data = (res && res.data) || {}
    const rows = Array.isArray(data.list) ? data.list : []
    reviews.value = rows
    // page/size 只认后端回显（本端点越界 400 不夹取，回显即请求值）
    const echoPage = Number(data.page)
    const echoSize = Number(data.size)
    if (Number.isFinite(echoPage) && echoPage >= 1) page.value = echoPage
    if (Number.isFinite(echoSize) && echoSize >= 1) size.value = echoSize
    const echoTotal = Number(data.total)
    total.value = Number.isFinite(echoTotal) && echoTotal >= 0 ? echoTotal : rows.length
    errorText.value = ''
    errorCode.value = 0
    forbiddenMessage.value = ''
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
    // 失败清空列表与总数（五态互斥，错误卡整屏替换 ready 态）
    reviews.value = []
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
      loadReviews(false)
    }
  }
}

// ==================== 分页 ====================
function onCurrentChange(v) {
  if (sizeJustChanged) return
  const target = Number(v)
  if (!Number.isFinite(target) || target < 1 || target === page.value) return
  if (retryCoolingBlocked()) return
  page.value = target
  // 换页留在 ready 原地换数据，不闪整页 loading
  loadReviews(false)
}
function onSizeChange(v) {
  const target = Number(v)
  if (!Number.isFinite(target) || target < 1 || target === size.value) return
  if (retryCoolingBlocked()) return
  sizeJustChanged = true
  setTimeout(() => { sizeJustChanged = false }, 0)
  size.value = target
  page.value = 1
  loadReviews(false)
}
// 读锁闸门覆盖换页/换档位出口：拦下时带实时剩余秒数 toast
function retryCoolingBlocked() {
  if (retryLock.value <= 0) return false
  ElMessage(coolingFullText(COOLING_LOCK_LABEL, retryLock.value))
  return true
}

// ==================== 回复弹窗 ====================
function openReply(r) {
  if (!r || replyingId.value === r.id) return
  replyTarget.value = r
  // 回填旧回复；null/undefined 归一空串（el-input 不吃 null）
  replyContent.value = (typeof r.replyContent === 'string') ? r.replyContent : ''
  replyOpen.value = true
}
function cancelReply() {
  if (replySubmitting.value) return
  replyOpen.value = false
  replyTarget.value = null
  replyContent.value = ''
}
// 点右上角关闭/遮罩：提交中一律不关
function onReplyBeforeClose(done) {
  if (replySubmitting.value) return
  replyTarget.value = null
  replyContent.value = ''
  done()
}
async function submitReply() {
  const target = replyTarget.value
  const content = replyContent.value.trim()
  if (!target || !content || replySubmitting.value) return
  replySubmitting.value = true
  replyingId.value = target.id
  try {
    const res = await replyMerchantReview(target.id, content)
    // 本地回写行内三值（不重拉列表）：replyer 沿用行上原值，缺则落「商家」，replyTime 取本地当前时刻
    const next = reviews.value.map((row) => {
      if (!row || row.id !== target.id) return row
      return Object.assign({}, row, {
        replyContent: content,
        replyer: row.replyer || '商家',
        replyTime: nowText()
      })
    })
    reviews.value = next
    replyOpen.value = false
    replyTarget.value = null
    replyContent.value = ''
    ElMessage((res && res.message) || '回复成功')
  } catch (e) {
    // 400/404/429 一律 toast 后端原文；401 已由 api 层跳登录，不再补 toast
    if (!(e && Number(e.code) === 401)) {
      ElMessage((e && e.message) || '回复失败，请稍后重试')
    }
  } finally {
    replySubmitting.value = false
    replyingId.value = null
  }
}

// 提交成功后的本地展示时刻（刚回完那一刻；回页重拉后由服务端 replyTime 覆盖）
function nowText() {
  const d = new Date()
  const p = (n) => String(n).padStart(2, '0')
  return d.getFullYear() + '-' + p(d.getMonth() + 1) + '-' + p(d.getDate()) + ' '
    + p(d.getHours()) + ':' + p(d.getMinutes()) + ':' + p(d.getSeconds())
}

// ==================== 渲染辅助 ====================
function rowKeyOf(r) {
  const id = r && r.id
  return (id === null || id === undefined || id === '') ? 'x' : 'r' + id
}
// images 非空字符串过滤后经 api 层 resolveFileUrl 拼后端基址（页面零自拼 BASE_URL）
function reviewImages(r) {
  const list = (r && Array.isArray(r.images)) ? r.images : []
  return list.filter((u) => typeof u === 'string' && u).map((u) => resolveFileUrl(u))
}
function keyOfImg(r, index) {
  return (r && r.id) + '-' + index
}
function onImgFail(key) {
  imgFail.value = Object.assign({}, imgFail.value, { [key]: true })
}
function imgFailed(key) {
  return imgFail.value[key] === true
}
// 星级截断 [1,5]（脏值兜 1，不出 0 星）
function clampRating(v) {
  const n = Number(v)
  if (!Number.isFinite(n)) return 1
  return Math.min(5, Math.max(1, n))
}

// ==================== 跳转 ====================
function goWorkspace() {
  router.push('/workspace')
}

onMounted(() => {
  loadReviews(true)
})
onUnmounted(() => {
  stopRetryLock()
})
</script>

<style scoped>
/* P12-3 第五批评价管理样式：色值全走 --mw-* / --el-* 变量，双主题随变量换肤 */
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
  background: var(--mw-card);
  border: 1px solid var(--mw-border);
  border-radius: 14px;
  overflow: hidden;
}
.review-item {
  padding: 16px 18px;
  border-bottom: 1px solid var(--el-border-color-lighter);
}
.review-item:last-child {
  border-bottom: none;
}
.review-head {
  display: flex;
  align-items: center;
  gap: 10px;
}
.review-dish {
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
.review-meta {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 10px;
  margin-top: 6px;
}
.review-stars {
  display: inline-flex;
  gap: 2px;
}
.star {
  font-size: 14px;
  line-height: 1.4;
  color: var(--el-text-color-placeholder);
}
.star-active {
  color: var(--mw-warn-text);
}
.review-time {
  font-size: 12px;
  color: var(--el-text-color-secondary);
  font-variant-numeric: tabular-nums;
}
.review-content {
  margin-top: 8px;
  font-size: 13px;
  color: var(--el-text-color-regular);
  line-height: 1.7;
  word-break: break-word;
}
.review-imgs {
  display: flex;
  flex-wrap: wrap;
  gap: 8px;
  margin-top: 10px;
}
.review-img {
  width: 84px;
  height: 84px;
  border-radius: 10px;
  overflow: hidden;
  background: var(--mw-card-soft);
  cursor: pointer;
}
.reply-bubble {
  margin-top: 10px;
  padding: 12px 14px;
  border-radius: 10px;
  background: var(--mw-active-bg);
  border-left: 3px solid var(--el-color-primary);
}
.reply-head {
  display: flex;
  align-items: baseline;
  justify-content: space-between;
  gap: 10px;
}
.reply-name {
  font-size: 13px;
  font-weight: 600;
  color: var(--el-color-primary);
}
.reply-time {
  flex-shrink: 0;
  font-size: 12px;
  color: var(--el-text-color-secondary);
  font-variant-numeric: tabular-nums;
}
.reply-content {
  margin-top: 4px;
  font-size: 13px;
  color: var(--el-text-color-regular);
  line-height: 1.7;
  word-break: break-word;
}
.reply-actions {
  display: flex;
  justify-content: flex-end;
  margin-top: 10px;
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
.reply-input-zone {
  position: relative;
}
.char-count {
  margin-top: 6px;
  font-size: 12px;
  color: var(--el-text-color-secondary);
  text-align: right;
  font-variant-numeric: tabular-nums;
}
.reply-sheet-actions {
  display: flex;
  justify-content: flex-end;
  gap: 8px;
}
.reply-sheet-actions .el-button + .el-button {
  margin-left: 0;
}
</style>

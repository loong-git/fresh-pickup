<template>
  <div class="page">
    <div class="page-head">
      <h2 class="page-title">工作台</h2>
      <el-tag type="info" effect="plain" size="small">本页只读</el-tag>
    </div>
    <p class="page-note">商家经营首页。今日数据只读展示，入口卡片可点进入各业务模块。</p>

    <!-- P12-3 工作台四态：loading / ready / forbidden / error -->
    <div v-if="viewState === 'loading'" class="state-box">
      <div class="state-title">正在加载商家资料</div>
      <div class="state-desc">工作台数据读取中…</div>
    </div>

    <div v-else-if="viewState === 'forbidden'" class="state-box">
      <div class="state-title">访问受限</div>
      <div class="state-desc">{{ errorText || '该账号未开通商家权限' }}</div>
      <el-button size="small" @click="loadMe">重新检查</el-button>
    </div>

    <div v-else-if="viewState === 'error'" class="state-box">
      <div class="state-title">读取失败</div>
      <div class="state-desc">{{ errorText || '商家资料加载失败，请稍后重试' }}</div>
      <el-button size="small" @click="loadMe">重试</el-button>
    </div>

    <template v-else>
      <!-- 商家资料卡 -->
      <div class="card merchant-card">
        <div class="merchant-head">
          <div class="merchant-name">{{ merchantName }}</div>
          <el-tag size="small" :type="auditTagType">{{ auditText }}</el-tag>
          <el-tag v-if="status" size="small" :type="statusTagType">{{ statusText }}</el-tag>
        </div>
        <div class="merchant-rows">
          <span class="merchant-row">联系人：{{ contactText }}</span>
          <span class="merchant-row">联系手机：{{ contactPhoneText }}</span>
        </div>
      </div>

      <!-- 今日经营 KPI 三格：销售额（券前）/ 订单数 / 取消单 -->
      <div v-if="todayStat" class="kpi-card">
        <div class="kpi-grid">
          <div class="kpi-item">
            <div class="kpi-value">¥{{ textOf(todayStat.gmvBeforeCoupon) }}</div>
            <div class="kpi-label">今日销售额（商品明细·券前）</div>
          </div>
          <div class="kpi-item">
            <div class="kpi-value">{{ textOf(todayStat.orderCount) }}<span class="kpi-unit">单</span></div>
            <div class="kpi-label">今日订单数</div>
          </div>
          <div v-if="todayStat.refundCount !== undefined && todayStat.refundCount !== null" class="kpi-item">
            <div class="kpi-value">{{ textOf(todayStat.refundCount) }}<span class="kpi-unit">单</span></div>
            <div class="kpi-label">取消单（含未付款）</div>
          </div>
        </div>
        <div v-if="todayStatTime" class="kpi-time">拉取于 {{ todayStatTime }}</div>
      </div>

      <!-- P12-3 入口卡片：全部业务模块已启用（第五批结算账单 + 评价管理接通，占位清空） -->
      <div class="card entry-card">
        <div class="entry-card-title">业务入口</div>
        <div class="entry-grid">
          <!-- 商品管理：可点入口（P12-3 第二批接通） -->
          <button
            type="button"
            class="entry-item entry-item-live"
            title="进入商品管理"
            @click="goDishes"
          >
            <span class="entry-icon" aria-hidden="true">
              <svg viewBox="0 0 24 24" width="20" height="20" stroke="currentColor" stroke-width="2" fill="none" stroke-linecap="round" stroke-linejoin="round">
                <path d="M6 2 3 6v14a2 2 0 0 0 2 2h14a2 2 0 0 0 2-2V6l-3-4z"></path>
                <line x1="3" y1="6" x2="21" y2="6"></line>
                <path d="M16 10a4 4 0 0 1-8 0"></path>
              </svg>
            </span>
            <span class="entry-name">商品管理</span>
            <span class="entry-desc">上新 / 改价 / 库存</span>
            <span class="entry-open">进入管理</span>
          </button>
          <!-- 备货单：P12-3 第三批接通（可点入口），保留今日待备徽标 -->
          <button
            type="button"
            class="entry-item entry-item-live"
            title="进入备货单"
            @click="goPickupPlan"
          >
            <span class="entry-icon" aria-hidden="true">
              <svg viewBox="0 0 24 24" width="20" height="20" stroke="currentColor" stroke-width="2" fill="none" stroke-linecap="round" stroke-linejoin="round">
                <path d="M21 16V8a2 2 0 0 0-1-1.73l-7-4a2 2 0 0 0-2 0l-7 4A2 2 0 0 0 3 8v8a2 2 0 0 0 1 1.73l7 4a2 2 0 0 0 2 0l7-4A2 2 0 0 0 21 16z"></path>
                <polyline points="3.27 6.96 12 12.01 20.73 6.96"></polyline>
                <line x1="12" y1="22.08" x2="12" y2="12"></line>
              </svg>
            </span>
            <span class="entry-name">备货单</span>
            <span class="entry-desc">备货 / 发货</span>
            <span class="entry-open">进入备货单</span>
            <span v-if="todayStockBadge > 0" class="entry-badge">{{ todayStockBadge > 99 ? '99+' : todayStockBadge }}</span>
          </button>
          <!-- P12-3 第四批：数据看板与营销参与态接通（可点入口） -->
          <button
            type="button"
            class="entry-item entry-item-live"
            title="进入数据看板"
            @click="goDashboard"
          >
            <span class="entry-icon" aria-hidden="true">
              <svg viewBox="0 0 24 24" width="20" height="20" stroke="currentColor" stroke-width="2" fill="none" stroke-linecap="round" stroke-linejoin="round">
                <line x1="18" y1="20" x2="18" y2="10"></line>
                <line x1="12" y1="20" x2="12" y2="4"></line>
                <line x1="6" y1="20" x2="6" y2="14"></line>
              </svg>
            </span>
            <span class="entry-name">数据看板</span>
            <span class="entry-desc">销量 / 取消</span>
            <span class="entry-open">进入数据看板</span>
          </button>
          <button
            type="button"
            class="entry-item entry-item-live"
            title="进入营销参与态"
            @click="goMarketing"
          >
            <span class="entry-icon" aria-hidden="true">
              <svg viewBox="0 0 24 24" width="20" height="20" stroke="currentColor" stroke-width="2" fill="none" stroke-linecap="round" stroke-linejoin="round">
                <polyline points="23 6 13.5 15.5 8.5 10.5 1 18"></polyline>
                <polyline points="17 6 23 6 23 12"></polyline>
              </svg>
            </span>
            <span class="entry-name">营销参与态</span>
            <span class="entry-desc">秒杀 / 免费领</span>
            <span class="entry-open">进入营销参与态</span>
          </button>
          <!-- P12-3 第五批：结算账单与评价管理接通（可点入口），占位卡片清空 -->
          <button
            type="button"
            class="entry-item entry-item-live"
            title="进入结算账单"
            @click="goSettlements"
          >
            <span class="entry-icon" aria-hidden="true">
              <svg viewBox="0 0 24 24" width="20" height="20" stroke="currentColor" stroke-width="2" fill="none" stroke-linecap="round" stroke-linejoin="round">
                <rect x="1" y="4" width="22" height="16" rx="2" ry="2"></rect>
                <line x1="1" y1="10" x2="23" y2="10"></line>
              </svg>
            </span>
            <span class="entry-name">结算账单</span>
            <span class="entry-desc">账期 / 对账</span>
            <span class="entry-open">进入结算账单</span>
          </button>
          <button
            type="button"
            class="entry-item entry-item-live"
            title="进入评价管理"
            @click="goReviews"
          >
            <span class="entry-icon" aria-hidden="true">
              <svg viewBox="0 0 24 24" width="20" height="20" stroke="currentColor" stroke-width="2" fill="none" stroke-linecap="round" stroke-linejoin="round">
                <path d="M21 15a2 2 0 0 1-2 2H7l-4 4V5a2 2 0 0 1 2-2h14a2 2 0 0 1 2 2z"></path>
              </svg>
            </span>
            <span class="entry-name">评价管理</span>
            <span class="entry-desc">查看 / 回复评价</span>
            <span class="entry-open">进入评价管理</span>
            <span v-if="pendingReplyCount > 0" class="entry-badge">{{ pendingReplyCount > 99 ? '99+' : pendingReplyCount }}</span>
          </button>
        </div>
      </div>
    </template>
  </div>
</template>

<script setup>
// P12-3 商家网页版工作台首页：商家资料 + 今日 KPI 三格 + 待办徽标 + 八个业务入口卡片（第五批起无占位）
// 每路失败各自静默（徽标失败不显、KPI 失败整卡不显），不挡工作台不弹错
import { computed, onMounted, ref } from 'vue'
import { useRouter } from 'vue-router'
import { getMerchantMe, getMerchantPickupPlan, getMerchantStat, getPendingReplyCount } from '../api'

const router = useRouter()
// P12-3 第二批：工作台「商品管理」入口点进列表页
const goDishes = () => {
  router.push('/dishes')
}
// P12-3 第三批：工作台「备货单」入口点进备货单页
const goPickupPlan = () => {
  router.push('/pickup-plan')
}
// P12-3 第四批：工作台「数据看板」「营销参与态」入口
const goDashboard = () => {
  router.push('/dashboard')
}
const goMarketing = () => {
  router.push('/marketing')
}
// P12-3 第五批：工作台「结算账单」「评价管理」入口
const goSettlements = () => {
  router.push('/settlements')
}
const goReviews = () => {
  router.push('/reviews')
}

const viewState = ref('loading')
const errorText = ref('')
const merchant = ref(null)

const todayStat = ref(null)
const todayStatTime = ref('')
const pendingReplyCount = ref(0)
const todayStockBadge = ref(0)

const MERCHANT_STATUS_TEXT = {
  active: '正常营业',
  suspended: '停业整顿',
  terminated: '已清退'
}
const AUDIT_TEXT = {
  pending: '资质审核中',
  approved: '资质已通过',
  rejected: '资质已驳回'
}

const merchantName = computed(() => (merchant.value && merchant.value.name) || '未命名商家')
const contactText = computed(() => (merchant.value && merchant.value.contactName) || '未填写')
const contactPhoneText = computed(() => (merchant.value && merchant.value.contactPhone) || '未填写')
const status = computed(() => (merchant.value && merchant.value.status) || '')
const statusText = computed(() => MERCHANT_STATUS_TEXT[status.value] || status.value)
const statusTagType = computed(() => (status.value === 'active' ? 'success' : status.value === 'suspended' ? 'warning' : 'danger'))

const auditStatus = computed(() => {
  const profile = merchant.value && merchant.value.profile
  return profile && profile.auditStatus ? profile.auditStatus : ''
})
const auditText = computed(() => {
  const s = auditStatus.value
  if (AUDIT_TEXT[s]) return AUDIT_TEXT[s]
  return s ? '未知状态：' + s : '资质状态未返回'
})
const auditTagType = computed(() => (auditStatus.value === 'approved' ? 'success' : auditStatus.value === 'rejected' ? 'danger' : 'warning'))

function textOf(v) {
  if (v === null || v === undefined || v === '') return '--'
  return String(v)
}

async function loadMe() {
  viewState.value = 'loading'
  errorText.value = ''
  try {
    const res = await getMerchantMe()
    const me = (res && res.data) || {}
    merchant.value = me
    if (me.role !== 'merchant') {
      viewState.value = 'forbidden'
      errorText.value = '账号已登录，但未绑定商家主体'
      return
    }
    viewState.value = 'ready'
  } catch (e) {
    const err = e || {}
    if (err.code === 403) {
      viewState.value = 'forbidden'
      errorText.value = err.message || '该账号未开通商家权限'
      return
    }
    // 401 由 api 层统一跳登录
    if (err.code === 401) return
    merchant.value = null
    viewState.value = 'error'
    errorText.value = err.message || ''
  }
}

function localToday() {
  const d = new Date()
  const p = (n) => String(n).padStart(2, '0')
  return d.getFullYear() + '-' + p(d.getMonth() + 1) + '-' + p(d.getDate())
}

function clockOf(ms) {
  const d = new Date(ms)
  if (!Number.isFinite(d.getTime())) return ''
  const p = (n) => String(n).padStart(2, '0')
  return p(d.getHours()) + ':' + p(d.getMinutes()) + ':' + p(d.getSeconds())
}

// 今日经营 KPI 三格：失败/空整卡不显
async function loadTodayStat() {
  try {
    const res = await getMerchantStat({ days: 1 })
    const data = (res && res.data && typeof res.data === 'object') ? res.data : null
    const hasBizKey = !!data && (data.gmvBeforeCoupon !== undefined || data.orderCount !== undefined)
    todayStat.value = hasBizKey ? data : null
    todayStatTime.value = hasBizKey ? clockOf(Date.now()) : ''
  } catch (e) {
    todayStat.value = null
    todayStatTime.value = ''
  }
}

// 今日待备徽标：Σ groups[].orderCount（失败/0 静默不显）
async function loadTodayStockBadge() {
  try {
    const res = await getMerchantPickupPlan({ date: localToday() })
    const data = (res && res.data && typeof res.data === 'object') ? res.data : {}
    const groups = Array.isArray(data.groups) ? data.groups : []
    let sum = 0
    groups.forEach((g) => {
      const n = Number(g && g.orderCount)
      if (Number.isFinite(n) && n > 0) sum += n
    })
    todayStockBadge.value = sum > 0 ? sum : 0
  } catch (e) {
    todayStockBadge.value = 0
  }
}

// 待回复评价数徽标：失败/0 静默不显
async function loadPendingReplyCount() {
  try {
    const res = await getPendingReplyCount()
    const data = (res && res.data && typeof res.data === 'object') ? res.data : {}
    const n = Number(data.count)
    pendingReplyCount.value = Number.isFinite(n) && n > 0 ? Math.floor(n) : 0
  } catch (e) {
    pendingReplyCount.value = 0
  }
}

onMounted(() => {
  loadMe()
  loadTodayStat()
  loadTodayStockBadge()
  loadPendingReplyCount()
})
</script>

<style scoped>
/* P12-3 工作台首页样式：卡片变量走 --mw-*，两主题随变量换肤 */
.card {
  background: var(--mw-card);
  border: 1px solid var(--mw-border);
  border-radius: 14px;
  padding: 18px 20px;
  margin-top: 16px;
}
.merchant-card {
  margin-top: 16px;
}
.merchant-head {
  display: flex;
  align-items: center;
  flex-wrap: wrap;
  gap: 8px;
  margin-bottom: 12px;
}
.merchant-name {
  font-size: 18px;
  font-weight: 700;
  color: var(--el-text-color-primary);
  margin-right: 4px;
}
.merchant-rows {
  display: flex;
  flex-wrap: wrap;
  gap: 18px;
  font-size: 13px;
  color: var(--el-text-color-regular);
}
.kpi-card {
  background: var(--mw-card);
  border: 1px solid var(--mw-border);
  border-radius: 14px;
  padding: 18px 20px;
  margin-top: 16px;
}
.kpi-grid {
  display: grid;
  grid-template-columns: repeat(3, minmax(0, 1fr));
  gap: 14px;
}
.kpi-item {
  background: var(--mw-card-soft);
  border-radius: 10px;
  padding: 14px 16px;
  min-width: 0;
}
.kpi-value {
  font-size: 24px;
  font-weight: 700;
  line-height: 1.3;
  color: var(--el-text-color-primary);
  font-variant-numeric: tabular-nums;
  overflow-wrap: anywhere;
}
.kpi-unit {
  font-size: 12px;
  font-weight: 400;
  margin-left: 3px;
  color: var(--el-text-color-secondary);
}
.kpi-label {
  margin-top: 6px;
  font-size: 12px;
  line-height: 1.5;
  color: var(--el-text-color-secondary);
}
.kpi-time {
  margin-top: 10px;
  font-size: 12px;
  color: var(--el-text-color-secondary);
}
.entry-card {
  margin-bottom: 20px;
}
.entry-card-title {
  font-size: 14px;
  font-weight: 600;
  color: var(--el-text-color-primary);
  margin-bottom: 12px;
}
.entry-grid {
  display: grid;
  grid-template-columns: repeat(3, minmax(0, 1fr));
  gap: 12px;
}
.entry-item {
  position: relative;
  display: flex;
  flex-direction: column;
  align-items: flex-start;
  gap: 6px;
  padding: 14px;
  border: 1px solid var(--mw-border);
  border-radius: 10px;
  background: var(--mw-card-soft);
  color: var(--el-text-color-secondary);
  text-align: left;
  cursor: not-allowed;
  opacity: 0.72;
}
.entry-icon {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  color: var(--el-color-primary);
}
.entry-name {
  font-size: 14px;
  font-weight: 600;
  color: var(--el-text-color-regular);
  margin: 0;
}
.entry-desc {
  font-size: 12px;
  line-height: 1.5;
  color: var(--el-text-color-secondary);
}
.entry-item-live {
  cursor: pointer;
  opacity: 1;
}
.entry-item-live:hover {
  border-color: var(--el-color-primary-light-5);
  background: var(--mw-card);
  color: var(--el-text-color-regular);
}
.entry-item-live .entry-name {
  color: var(--el-text-color-primary);
}
.entry-open {
  margin-top: 2px;
  font-size: 11px;
  color: var(--el-color-primary);
}
.entry-badge {
  position: absolute;
  top: 10px;
  right: 10px;
  min-width: 18px;
  height: 18px;
  padding: 0 5px;
  border-radius: 9px;
  background: var(--el-color-danger);
  color: #FFFFFF;
  font-size: 11px;
  line-height: 18px;
  text-align: center;
}
@media (max-width: 900px) {
  .kpi-grid,
  .entry-grid {
    grid-template-columns: repeat(2, minmax(0, 1fr));
  }
}
@media (max-width: 600px) {
  .kpi-grid,
  .entry-grid {
    grid-template-columns: minmax(0, 1fr);
  }
}
</style>

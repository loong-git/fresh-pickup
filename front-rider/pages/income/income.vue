<template>
  <view class="page">
    <view class="app-bar">
      <button class="back-button" aria-label="返回" @click="back">‹</button>
      <text class="title">我的收入</text>
      <button class="refresh-button" :disabled="loading" aria-label="刷新收入" @click="loadAll">↻</button>
    </view>

    <view v-if="error" class="state-panel">
      <text class="state-title">收入数据加载失败</text>
      <text class="state-copy">{{ error }}</text>
      <button class="outline-button" @click="loadAll">重新加载</button>
    </view>

    <template v-else>
      <view class="balance-band">
        <view class="balance-top">
          <view><text class="balance-label">待月结金额</text><text class="balance-value"><text class="currency">¥</text>{{ money(monthlyDue) }}</text></view>
          <text class="settlement-day">每月 5 日统一结算</text>
        </view>
        <text class="rule-copy">按自然月归集配送收入，次月 5 日生成结算单，经平台审核后统一打款</text>
      </view>

      <view class="withdraw-rules">
        <view class="rules-head"><text class="rules-title">月结规则</text><text class="rules-badge">自然月结算</text></view>
        <view class="rule-row"><text class="rule-label">归集周期</text><text class="rule-value">每月 1 日至月末</text></view>
        <view class="rule-row"><text class="rule-label">结算日期</text><text class="rule-value">次月 5 日生成结算单</text></view>
        <view class="rule-row"><text class="rule-label">打款方式</text><text class="rule-value">平台审核后统一打款</text></view>
        <text class="rules-note">月结单生成后，金额会进入审核流程。微信转账需按页面提示确认；线下打款以平台结算状态为准。</text>
      </view>

      <view class="summary-grid">
        <view class="summary-item"><text class="summary-value">¥{{ money(wallet.todayIncome) }}</text><text class="summary-label">今日收入</text></view>
        <view class="summary-item"><text class="summary-value">¥{{ money(wallet.pendingBalance) }}</text><text class="summary-label">本月待归集</text></view>
        <view class="summary-item"><text class="summary-value">¥{{ money(wallet.frozenBalance) }}</text><text class="summary-label">月结审核中</text></view>
        <view class="summary-item"><text class="summary-value">¥{{ money(wallet.withdrawnTotal) }}</text><text class="summary-label">累计已打款</text></view>
      </view>

      <view class="tabs">
        <view class="tab" :class="{ active: activeTab === 'income' }" @click="activeTab = 'income'">收入明细</view>
        <view class="tab" :class="{ active: activeTab === 'withdrawal' }" @click="activeTab = 'withdrawal'">月结记录</view>
      </view>

      <view v-if="activeTab === 'income'" class="list">
        <view v-if="incomes.length === 0" class="empty">完成配送后，收入明细会显示在这里</view>
        <view v-for="item in incomes" :key="item.id" class="list-row">
          <view class="row-main">
            <text class="row-title">配送订单 {{ item.orderId }}</text>
            <text class="row-time">{{ item.deliveredAt || '' }}</text>
            <view class="fee-detail">
              <text>基础 ¥{{ money(item.baseFee) }}</text><text>里程 ¥{{ money(item.distanceFee) }}</text><text v-if="Number(item.nightBonus) > 0">夜间 ¥{{ money(item.nightBonus) }}</text>
            </view>
          </view>
          <view class="row-side"><text class="amount">+¥{{ money(item.totalAmount) }}</text><text class="status" :class="item.status">{{ incomeStatus(item.status) }}</text></view>
        </view>
      </view>

      <view v-else class="list">
        <view v-if="withdrawals.length === 0" class="empty">暂无月结记录</view>
        <view v-for="item in withdrawals" :key="item.id" class="list-row">
          <view class="row-main">
            <text class="row-title">{{ item.settlementMonth ? item.settlementMonth + ' 月度结算' : '历史提现记录' }}</text>
            <text class="row-time">{{ item.createdAt || '' }} · {{ item.payoutAccountMasked || '实名账户' }}</text>
            <text v-if="item.reviewNote" class="review-note">备注：{{ item.reviewNote }}</text>
            <text v-if="item.transferFailReason" class="review-note">微信提示：{{ item.transferFailReason }}</text>
            <button
              v-if="canSyncTransfer(item)"
              class="transfer-action"
              :disabled="processingId === item.id"
              @click="continueTransfer(item)"
            >{{ transferActionText(item) }}</button>
          </view>
          <view class="row-side"><text class="amount negative">-¥{{ money(item.amount) }}</text><text class="status" :class="item.status">{{ withdrawalStatus(item) }}</text></view>
        </view>
      </view>
    </template>

    <view class="bottom-safe-space"></view>
  </view>
</template>

<script>
import { getRiderWallet, getRiderIncomes, getRiderWithdrawals, refreshRiderWithdrawal } from '@/api/index.js'

export default {
  data: () => ({ wallet: {}, incomes: [], withdrawals: [], activeTab: 'income', loading: false, error: '', processingId: null }),
  computed: {
    monthlyDue() { return Number(this.wallet.pendingBalance || 0) + Number(this.wallet.availableBalance || 0) }
  },
  onShow() { this.loadAll() },
  onPullDownRefresh() { this.loadAll().finally(() => uni.stopPullDownRefresh()) },
  methods: {
    async loadAll() {
      if (this.loading) return
      this.loading = true; this.error = ''
      try {
        const [wallet, incomes, withdrawals] = await Promise.all([getRiderWallet(), getRiderIncomes(), getRiderWithdrawals()])
        this.wallet = wallet.data || {}
        this.incomes = (incomes.data && incomes.data.list) || []
        this.withdrawals = (withdrawals.data && withdrawals.data.list) || []
      } catch (e) { this.error = e.message || '请检查网络后重试' }
      finally { this.loading = false }
    },
    back() { uni.navigateBack({ fail: () => uni.reLaunch({ url: '/pages/orders/orders' }) }) },
    money(value) { return Number(value || 0).toFixed(2) },
    incomeStatus(value) { return ({ pending: '待结算', available: '待月结', reversed: '已冲回' }[value] || value) },
    withdrawalStatus(item) {
      if (item.status === 'paid' || item.transferState === 'SUCCESS') return '已到账'
      if (item.status === 'rejected') return '已退回'
      return ({ WAIT_USER_CONFIRM: '待确认收款', ACCEPTED: '微信已受理', PROCESSING: '资金处理中', TRANSFERING: '转账中', CANCELING: '撤销中' }[item.transferState]
        || ({ pending: '审核中', approved: '处理中' }[item.status] || item.status))
    },
    canSyncTransfer(item) {
      return item && item.payoutMethod === 'wechat_auto' && item.status === 'approved'
    },
    transferActionText(item) {
      if (this.processingId === item.id) return '正在同步…'
      return item.transferState === 'WAIT_USER_CONFIRM' && item.packageInfo ? '确认收款' : '同步状态'
    },
    async continueTransfer(item) {
      if (this.processingId) return
      this.processingId = item.id
      try {
        // 列表接口只返回提现记录，不包含拉起微信收款所需的商户号和 AppID。
        // 每次操作前重新同步，避免把空 mchId/appId 传给 wx.requestMerchantTransfer。
        const response = await refreshRiderWithdrawal(item.id)
        const current = response.data || {}
        if (current.transferState === 'WAIT_USER_CONFIRM' && current.packageInfo) {
          await this.openMerchantTransfer(current)
        } else {
          uni.showToast({ title: this.withdrawalStatus(current), icon: 'none' })
        }
        await this.loadAll()
      } catch (e) {
        uni.showToast({ title: e.message || '同步失败，请稍后重试', icon: 'none' })
      } finally {
        this.processingId = null
      }
    },
    openMerchantTransfer(item) {
      return new Promise((resolve, reject) => {
        // #ifdef MP-WEIXIN
        if (!wx.canIUse || !wx.canIUse('requestMerchantTransfer')) {
          reject({ message: '微信版本过低，请升级微信后确认收款' })
          return
        }
        wx.requestMerchantTransfer({
          mchId: item.merchantId,
          appId: item.appId,
          package: item.packageInfo,
          success: async () => {
            uni.showLoading({ title: '正在确认到账' })
            try {
              await refreshRiderWithdrawal(item.id)
              uni.showToast({ title: '收款结果已同步', icon: 'success' })
              resolve()
            } catch (e) { reject(e) }
            finally { uni.hideLoading() }
          },
          fail: result => {
            const cancelled = result && String(result.errMsg || result.err_msg || '').includes('cancel')
            if (cancelled) {
              uni.showToast({ title: '尚未确认收款，可稍后继续', icon: 'none' })
              resolve()
            } else {
              const detail = result && (result.errMsg || result.err_msg)
              reject({ message: detail ? `微信收款页打开失败：${detail}` : '微信收款页打开失败，请稍后重试' })
            }
          }
        })
        // #endif
        // #ifndef MP-WEIXIN
        reject({ message: '请在微信小程序内确认收款' })
        // #endif
      })
    }
  }
}
</script>

<style scoped>
.page{min-height:100vh;padding:calc(24rpx + env(safe-area-inset-top)) 28rpx 0;background:#f3f5f6;box-sizing:border-box;color:#202124}.app-bar{display:grid;grid-template-columns:68rpx 1fr 68rpx;align-items:center;padding:8rpx 0 24rpx}.title{text-align:center;font-size:32rpx;font-weight:700}.back-button,.refresh-button{display:flex;align-items:center;justify-content:center;width:66rpx;height:66rpx;margin:0;padding:0;border:1rpx solid #e1e5e6;border-radius:50%;background:#fff;color:#3d4446;font-size:42rpx;line-height:1}.back-button::after,.refresh-button::after,.outline-button::after,.transfer-action::after{border:0}.balance-band{padding:30rpx 28rpx;background:#d93636;border-radius:12rpx;color:#fff}.balance-top{display:flex;align-items:center;justify-content:space-between;gap:12rpx}.balance-label{display:block;font-size:22rpx;opacity:.86}.balance-value{display:block;margin-top:9rpx;font-size:54rpx;font-weight:750;line-height:1}.currency{margin-right:5rpx;font-size:28rpx}.settlement-day{flex-shrink:0;padding:12rpx 18rpx;border-radius:7rpx;background:#fff;color:#b72f2f;font-size:21rpx;font-weight:650}.rule-copy{display:block;margin-top:18rpx;font-size:20rpx;opacity:.86}.withdraw-rules{margin-top:18rpx;padding:25rpx 24rpx;border:1rpx solid #e4e7e8;border-radius:10rpx;background:#fff}.rules-head{display:flex;align-items:center;justify-content:space-between;margin-bottom:13rpx}.rules-title{font-size:27rpx;font-weight:700}.rules-badge{padding:5rpx 10rpx;border-radius:5rpx;background:#e8f4ed;color:#2e7650;font-size:18rpx}.rule-row{display:grid;grid-template-columns:130rpx 1fr;gap:14rpx;padding:12rpx 0;border-bottom:1rpx solid #eef0f1;font-size:21rpx;line-height:1.5}.rule-label{color:#7c8486}.rule-value{color:#303638;text-align:right}.rules-note{display:block;margin-top:15rpx;color:#7b8385;font-size:19rpx;line-height:1.6}.summary-grid{display:grid;grid-template-columns:1fr 1fr;margin-top:18rpx;background:#fff;border:1rpx solid #e6e9ea;border-radius:10rpx}.summary-item{display:flex;flex-direction:column;gap:8rpx;padding:23rpx 22rpx}.summary-item:nth-child(odd){border-right:1rpx solid #eceeef}.summary-item:nth-child(-n+2){border-bottom:1rpx solid #eceeef}.summary-value{font-size:29rpx;font-weight:700}.summary-label{color:#7b8385;font-size:20rpx}.tabs{display:flex;margin:28rpx 0 6rpx;border-bottom:1rpx solid #dfe3e4}.tab{position:relative;flex:1;padding:18rpx 0;text-align:center;color:#727a7d;font-size:24rpx}.tab.active{color:#d12f2f;font-weight:700}.tab.active::after{position:absolute;right:28%;bottom:-1rpx;left:28%;height:4rpx;background:#d93636;border-radius:4rpx;content:''}.list{background:#fff;border-radius:9rpx}.list-row{display:flex;align-items:flex-start;justify-content:space-between;gap:16rpx;padding:24rpx;border-bottom:1rpx solid #eceeef}.list-row:last-child{border-bottom:0}.row-main{min-width:0}.row-title{display:block;font-size:24rpx;font-weight:650;word-break:break-word}.row-time{display:block;margin-top:8rpx;color:#92999b;font-size:19rpx}.fee-detail{display:flex;flex-wrap:wrap;gap:13rpx;margin-top:11rpx;color:#687073;font-size:19rpx}.review-note{display:block;margin-top:9rpx;color:#8b5f35;font-size:19rpx}.transfer-action{width:auto;height:54rpx;margin:16rpx 0 0;padding:0 20rpx;border:1rpx solid #d93636;border-radius:7rpx;background:#fff;color:#c92f2f;font-size:20rpx;line-height:52rpx}.transfer-action[disabled]{opacity:.55}.row-side{flex-shrink:0;text-align:right}.amount{display:block;color:#c92f2f;font-size:26rpx;font-weight:750}.amount.negative{color:#343a3c}.status{display:inline-block;margin-top:9rpx;padding:5rpx 9rpx;border-radius:5rpx;background:#f0f2f3;color:#656d70;font-size:18rpx}.status.available,.status.paid{background:#e5f5ed;color:#28794f}.status.pending{background:#fff0e3;color:#a85a17}.status.approved{background:#e9f2ff;color:#3268a7}.status.rejected,.status.reversed{background:#f0f2f3;color:#687073}.empty{padding:90rpx 30rpx;text-align:center;color:#92999b;font-size:22rpx}.state-panel{display:flex;min-height:500rpx;flex-direction:column;align-items:center;justify-content:center;text-align:center}.state-title{font-size:27rpx;font-weight:650}.state-copy{margin-top:11rpx;color:#81898c;font-size:22rpx}.outline-button{height:62rpx;margin-top:22rpx;padding:0 24rpx;border:1rpx solid #d8dddf;border-radius:7rpx;background:#fff;color:#41484a;font-size:22rpx;line-height:60rpx}.bottom-safe-space{height:calc(30rpx + env(safe-area-inset-bottom))}
</style>

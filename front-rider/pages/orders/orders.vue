<template>
  <view class="page">
    <view class="hero">
      <view class="hero-top">
        <view class="brand-lockup">
          <image v-if="!logoFailed" class="logo-mark" :src="brandAvatar" mode="aspectFill" @error="handleLogoError" />
          <view v-else class="logo-fallback"><text>兔</text></view>
          <view class="brand-copy">
            <view class="brand-line">
              <text class="brand">快兔配送</text>
              <view class="hero-actions">
                <button class="hero-action" aria-label="刷新任务" :disabled="loading" @click="load"><text :class="{ spinning: loading }">↻</text></button>
                <button class="hero-action" aria-label="更多操作" @click="openHeroMenu">⋯</button>
              </view>
            </view>
            <text class="brand-subtitle">配送工作台</text>
          </view>
        </view>
      </view>

      <view class="hero-status">
        <view>
          <text class="hero-kicker">{{ riderDisplayName }} · {{ dispatchModeText }}</text>
          <text class="hero-title">{{ isAvailable ? '在线接单中' : '在线休息中' }}</text>
          <text class="hero-copy">{{ isAvailable ? '新订单会按规则自动分配给你' : '开启接单后才会收到新任务' }}</text>
        </view>
        <view class="availability-toggle" :class="{ active: isAvailable }" role="switch" :aria-checked="String(isAvailable)" @click="toggleAvailability">
          <view class="toggle-thumb"></view>
        </view>
      </view>

      <view class="hero-stats">
        <view class="hero-stat"><text class="hero-stat-value">{{ completedCount }}</text><text class="hero-stat-label">今日完成</text></view>
        <view class="hero-stat-divider"></view>
        <view class="hero-stat"><text class="hero-stat-value">{{ activeCount }}</text><text class="hero-stat-label">配送中</text></view>
        <view class="hero-stat-divider"></view>
        <view class="hero-stat"><text class="hero-stat-value">{{ availableCount }}</text><text class="hero-stat-label">待接单</text></view>
      </view>
    </view>

    <view class="content">
      <view class="quick-menu">
        <view v-for="item in quickMenus" :key="item.key" class="quick-row" @click="handleMenu(item.key)">
          <view class="quick-icon" :class="'quick-icon-' + item.key">{{ item.icon }}</view>
          <text class="quick-label">{{ item.label }}</text>
          <text v-if="item.key === 'available'" class="quick-count">{{ availableCount }}</text>
          <text v-else-if="item.key === 'active'" class="quick-count">{{ activeCount }}</text>
          <text v-else-if="item.key === 'scheduled'" class="quick-count">{{ scheduledCount }}</text>
          <text v-else-if="item.key === 'rating'" class="quick-rating">{{ ratingScore }}</text>
          <text v-else-if="item.key === 'schedule'" class="quick-hint">今日</text>
          <text class="quick-arrow">›</text>
        </view>
      </view>

      <view class="mode-strip">
        <view class="mode-icon">↗</view>
        <view class="mode-copy"><text class="mode-title">{{ modeTitle }}</text><text class="mode-detail">小时达 ≤{{ instantTargetMinutes }} 分钟 · 预约单按时间段提前派送</text></view>
        <view class="sync-state"><text class="location-dot" :class="{ online: locationTracking }"></text><text class="update-time">{{ locationStatus }}</text></view>
      </view>

      <view class="section-heading"><text class="section-title">配送任务</text><text class="section-link" @click="load">刷新</text></view>
      <view class="filter-bar">
        <view v-for="item in filters" :key="item.key" class="filter-option" :class="{ selected: activeFilter === item.key }" @click="activeFilter = item.key">
          <text>{{ item.label }}</text><text v-if="item.key === 'available' && availableCount" class="filter-count">{{ availableCount }}</text>
        </view>
      </view>

      <view v-if="error" class="state-panel"><text class="state-title">{{ errorTitle }}</text><text class="state-copy">{{ error }}</text><view class="error-actions"><button class="outline-button" @click="load">重新加载</button><button v-if="errorTitle === '账号暂不可接单'" class="outline-button" @click="logout">切换账号</button></view></view>
      <view v-else-if="loading && !loaded" class="state-panel"><view class="loader"></view><text class="state-copy">正在同步任务…</text></view>
      <view v-else-if="filteredOrders.length === 0" class="state-panel"><view class="empty-mark">✓</view><text class="state-title">{{ emptyTitle }}</text><text class="state-copy">{{ emptyCopy }}</text><button class="outline-button" :disabled="loading" @click="load">刷新任务</button></view>

      <view v-else class="task-list">
        <view v-for="order in filteredOrders" :key="order.orderId" class="task-card">
          <view class="task-topline">
            <view class="task-kind"><text class="kind-mark" :class="order.fulfillmentType === 'scheduled_delivery' ? 'scheduled' : 'instant'">{{ order.fulfillmentType === 'scheduled_delivery' ? '约' : '达' }}</text><text class="task-kind-label">{{ order.fulfillmentType === 'scheduled_delivery' ? '预约送货' : '小时达' }}</text></view>
            <text class="status-pill" :class="'status-' + order.deliveryStatus">{{ statusText(order) }}</text>
          </view>
          <view class="order-number-row"><text class="order-number">订单 {{ order.orderId }}</text><text class="order-time">{{ formatTime(order.createTime) }}</text></view>
          <view class="schedule-row"><text class="schedule-label">{{ order.fulfillmentType === 'scheduled_delivery' ? '预约时段' : '配送要求' }}</text><text class="schedule-value">{{ scheduleText(order) }}</text></view>
          <view class="address-block"><view class="address-dot"></view><view class="address-content"><text class="address-label">送达地址</text><text class="address-text">{{ order.deliveryAddress || '用户暂未填写地址' }}</text></view></view>
          <view class="recipient-row"><view class="recipient-info"><text class="recipient-name">{{ order.recipientName || '收货人' }}</text><text class="recipient-phone">{{ maskedPhone(order.phone) }}</text></view><button v-if="order.phone" class="contact-button" aria-label="联系收货人" @click="callRecipient(order.phone)">☎ 联系</button></view>
          <view class="task-footer"><text class="order-total">订单金额 <text class="price">¥{{ money(order.totalPrice) }}</text></text><button v-if="order.deliveryLatitude != null && order.deliveryLongitude != null" class="map-button" aria-label="导航到收货地址" @click="openMap(order)">⌖ 导航</button><text v-else class="no-map">暂无地图坐标</text></view>
          <button v-if="nextAction(order)" class="primary-button" :disabled="busyOrderId === order.orderId" @tap.stop="confirmAction(order)">{{ busyOrderId === order.orderId ? '处理中…' : nextAction(order).label }}</button>
          <view v-else class="completed-note"><text class="completed-check">✓</text> 配送已完成</view>
        </view>
      </view>
    </view>

    <view class="bottom-nav">
      <view class="nav-item active"><text class="nav-icon">⌂</text><text>首页</text></view>
      <view class="nav-item" @click="focusTasks"><text class="nav-icon">▣</text><text>订单</text></view>
      <view class="nav-item" @click="openIncome"><text class="nav-icon">¥</text><text>收入</text></view>
      <view class="nav-item" @click="showProfile"><text class="nav-icon">◎</text><text>我的</text></view>
    </view>
  </view>
</template>

<script>
import { getOrders, getRiderConfig, getUserProfile, updateRiderLocation, acceptOrder, arriveStoreOrder, pickupOrder, deliverOrder, TOKEN_KEY, RIDER_USER_KEY } from '@/api/index.js'
import riderLogo from '@/static/images/kuaintu-rider-logo.png'

const AVAILABILITY_KEY = 'rider_accepting_enabled'

const STATUS_LABELS = {
  awaiting_assignment: '待接单',
  accepted: '已接单',
  arrived_store: '已到店',
  picked_up: '配送中',
  delivered: '已送达'
}

export default {
  data: () => ({
    riderLogo,
    logoFailed: false,
    riderUser: {},
    riderAvatarPath: '',
    orders: [],
    loaded: false,
    loading: false,
    error: '',
    activeFilter: 'all',
    busyOrderId: '',
    updatedAt: '',
    deliveryConfig: null,
    isAvailable: true,
    quickMenus: [
      { key: 'available', icon: '↗', label: '待接单' },
      { key: 'active', icon: '⌁', label: '进行中' },
      { key: 'scheduled', icon: '▣', label: '预约任务' },
      { key: 'map', icon: '⌖', label: '订单地图' },
      { key: 'income', icon: '¥', label: '收入明细' },
      { key: 'rating', icon: '★', label: '我的评价' },
      { key: 'schedule', icon: '◷', label: '排班/在线时段' },
      { key: 'help', icon: '?', label: '规则与帮助' }
    ],
    locationTracking: false,
    locationError: '',
    filters: [
      { key: 'all', label: '全部' },
      { key: 'available', label: '待接单' },
      { key: 'active', label: '配送中' },
      { key: 'scheduled', label: '预约任务' },
      { key: 'completed', label: '已完成' }
    ]
  }),
  computed: {
    brandAvatar() {
      const avatar = String(this.riderUser && this.riderUser.avatar || '')
      if (this.riderAvatarPath) return this.riderAvatarPath
      return this.isDataAvatar(avatar) ? this.riderLogo : (avatar || this.riderLogo)
    },
    filteredOrders() {
      if (this.activeFilter === 'available') return this.orders.filter(order => order.deliveryStatus === 'awaiting_assignment')
      if (this.activeFilter === 'active') return this.orders.filter(order => ['accepted', 'arrived_store', 'picked_up'].includes(order.deliveryStatus))
      if (this.activeFilter === 'scheduled') return this.orders.filter(order => order.fulfillmentType === 'scheduled_delivery' && order.deliveryStatus !== 'delivered')
      if (this.activeFilter === 'completed') return this.orders.filter(order => order.deliveryStatus === 'delivered')
      return this.orders
    },
    availableCount() {
      return this.orders.filter(order => order.deliveryStatus === 'awaiting_assignment').length
    },
    activeCount() {
      return this.orders.filter(order => ['accepted', 'arrived_store', 'picked_up'].includes(order.deliveryStatus)).length
    },
    scheduledCount() {
      return this.orders.filter(order => order.fulfillmentType === 'scheduled_delivery' && order.deliveryStatus !== 'delivered').length
    },
    ratingScore() {
      const value = Number(this.riderUser && (this.riderUser.serviceScore ?? this.riderUser.riderServiceScore))
      return Number.isFinite(value) && value >= 0 ? value.toFixed(1) : '0.0'
    },
    completedCount() {
      const now = new Date()
      const today = `${now.getFullYear()}-${String(now.getMonth() + 1).padStart(2, '0')}-${String(now.getDate()).padStart(2, '0')}`
      return this.orders.filter(order => order.deliveryStatus === 'delivered' && String(order.deliveredAt || '').slice(0, 10) === today).length
    },
    locationStatus() {
      if (this.loading) return '正在刷新任务'
      if (this.locationError) return this.locationError
      if (this.locationTracking) return '配送位置同步中'
      return this.updatedAt ? `更新于 ${this.updatedAt}` : '等待同步'
    },
    errorTitle() {
      return /骑手权限|开通|not_rider/i.test(this.error) ? '账号暂不可接单' : '任务同步失败'
    },
    emptyTitle() {
      return this.activeFilter === 'all' ? '当前没有配送任务' : '这里暂时没有订单'
    },
    emptyCopy() {
      return this.activeFilter === 'all'
        ? '新订单会自动出现在任务列表中，稍后可刷新查看。'
        : '切换其他任务状态，或刷新查看最新订单。'
    },
    riderDisplayName() {
      return this.riderUser.nickname || this.riderUser.name || '骑手'
    },
    dispatchModeText() {
      const mode = this.deliveryConfig && this.deliveryConfig.dispatchMode
      return mode === 'auto' ? '自动派单' : mode === 'hybrid' ? '混合派单' : '抢单模式'
    },
    modeTitle() {
      return `${this.dispatchModeText} · 位置${this.locationTracking ? '同步中' : '待同步'}`
    },
    instantTargetMinutes() {
      return Math.max(1, Number(this.deliveryConfig && this.deliveryConfig.instantTargetMinutes) || 60)
    }
  },
  onShow() {
    this.riderUser = uni.getStorageSync(RIDER_USER_KEY) || {}
    this.riderAvatarPath = ''
    this.materializeAvatar(this.riderUser.avatar)
    const storedAvailability = uni.getStorageSync(AVAILABILITY_KEY)
    this.isAvailable = storedAvailability === '' || storedAvailability === null ? true : Boolean(storedAvailability)
    if (!uni.getStorageSync(TOKEN_KEY)) {
      uni.reLaunch({ url: '/pages/login/login' })
      return
    }
    this.refreshRiderProfile()
    this.prepareTracking()
  },
  onHide() {
    // 配送中必须保留微信后台定位；否则小程序一退到后台，买家端 90 秒后就会隐藏骑手位置。
    if (this.activeCount <= 0) this.stopLocationTracking()
  },
  onUnload() { this.stopLocationTracking() },
  onPullDownRefresh() {
    this.load().finally(() => uni.stopPullDownRefresh())
  },
  methods: {
    async refreshRiderProfile() {
      try {
        const response = await getUserProfile()
        const profile = response.data || {}
        this.riderUser = {
          ...this.riderUser,
          ...profile,
          nickname: profile.nickname || this.riderUser.nickname || this.riderUser.name || '骑手'
        }
        uni.setStorageSync(RIDER_USER_KEY, this.riderUser)
        await this.materializeAvatar(this.riderUser.avatar)
      } catch (_) {
        // 资料同步失败不阻断接单页，继续使用本地缓存。
      }
    },
    toggleAvailability() {
      this.isAvailable = !this.isAvailable
      uni.setStorageSync(AVAILABILITY_KEY, this.isAvailable)
      if (!this.isAvailable) this.stopLocationTracking()
      else this.syncLocationTracking()
      uni.showToast({ title: this.isAvailable ? '已进入接单状态' : '已暂停接单', icon: 'none' })
    },
    handleMenu(key) {
      if (key === 'available') this.activeFilter = 'available'
      else if (key === 'active') this.activeFilter = 'active'
      else if (key === 'scheduled') {
        this.activeFilter = 'scheduled'
        uni.showToast({ title: '已切换到预约任务', icon: 'none' })
      } else if (key === 'income') this.openIncome()
      else if (key === 'map') {
        const order = this.orders.find(item => ['accepted', 'arrived_store', 'picked_up'].includes(item.deliveryStatus) && item.deliveryLatitude != null && item.deliveryLongitude != null)
        if (order) this.openMap(order)
        else uni.showToast({ title: '当前没有可导航的配送订单', icon: 'none' })
      } else if (key === 'schedule') this.showScheduleInfo()
      else if (key === 'rating') this.showRatingInfo()
      else this.showHelpInfo()
      if (['available', 'active', 'scheduled'].includes(key)) uni.pageScrollTo({ scrollTop: 530, duration: 240 })
    },
    openHeroMenu() {
      uni.showActionSheet({
        itemList: ['个人中心', '收入明细', '刷新任务', '退出当前账号'],
        success: result => {
          if (result.tapIndex === 0) this.showProfile()
          else if (result.tapIndex === 1) this.openIncome()
          else if (result.tapIndex === 2) this.load()
          else if (result.tapIndex === 3) {
            uni.showModal({
              title: '退出当前账号',
              content: '退出后需要重新登录骑手账号，是否继续？',
              confirmText: '退出',
              confirmColor: '#d93636',
              success: modal => { if (modal.confirm) this.logout() }
            })
          }
        }
      })
    },
    showScheduleInfo() {
      uni.showModal({
        title: '排班与在线时段',
        content: `当前状态：${this.isAvailable ? '在线接单中' : '在线休息中'}\n\n接单开关由你在首页控制；运营后台配置的排班时段会在这里同步显示。`,
        showCancel: false,
        confirmText: '知道了'
      })
    },
    showRatingInfo() {
      uni.showModal({
        title: '我的评价',
        content: `当前服务评分：${this.ratingScore}\n\n完成配送并获得买家评价后，评分会自动更新。`,
        showCancel: false,
        confirmText: '知道了'
      })
    },
    showHelpInfo() {
      uni.showModal({
        title: '规则与帮助',
        content: '1. 在线接单后才会收到新任务。\n2. 接单后依次确认“已到店”“确认已取货”“已送达”。\n3. 配送中会按授权状态同步位置。\n4. 遇到异常可先刷新任务，再联系运营。',
        showCancel: false,
        confirmText: '知道了'
      })
    },
    focusTasks() {
      this.activeFilter = 'all'
      uni.pageScrollTo({ scrollTop: 460, duration: 240 })
    },
    handleLogoError() {
      this.logoFailed = true
    },
    isDataAvatar(value) {
      return /^data:image\/(jpeg|png|webp);base64,/i.test(String(value || ''))
    },
    materializeAvatar(value) {
      const avatar = String(value || '')
      if (!avatar) {
        this.riderAvatarPath = ''
        return Promise.resolve()
      }
      if (!this.isDataAvatar(avatar)) {
        this.riderAvatarPath = avatar
        return Promise.resolve()
      }
      // #ifdef MP-WEIXIN
      return new Promise(resolve => {
        try {
          const match = avatar.match(/^data:image\/(jpeg|png|webp);base64,(.+)$/i)
          const fs = wx.getFileSystemManager && wx.getFileSystemManager()
          const root = wx.env && wx.env.USER_DATA_PATH
          if (!match || !fs || !root) {
            this.riderAvatarPath = ''
            resolve()
            return
          }
          const filePath = `${root}/kuaintu-rider-avatar.${match[1].toLowerCase()}`
          fs.writeFile({
            filePath,
            data: match[2],
            encoding: 'base64',
            success: () => { this.riderAvatarPath = filePath; resolve() },
            fail: () => { this.riderAvatarPath = ''; resolve() }
          })
        } catch (_) {
          this.riderAvatarPath = ''
          resolve()
        }
      })
      // #endif
      // #ifndef MP-WEIXIN
      this.riderAvatarPath = avatar
      return Promise.resolve()
      // #endif
    },
    showProfile() {
      uni.navigateTo({ url: '/pages/profile/profile' })
    },
    async prepareTracking() {
      try {
        const response = await getRiderConfig()
        this.deliveryConfig = response.data || null
      } catch (_) {
        this.deliveryConfig = null
      }
      await this.load()
    },
    async load(options = {}) {
      if (this.loading) return
      this.loading = true
      if (!options.preserveOnError) this.error = ''
      try {
        const response = await getOrders()
        this.orders = (response.data && response.data.list) || []
        this.error = ''
        this.updatedAt = new Date().toLocaleTimeString('zh-CN', { hour: '2-digit', minute: '2-digit' })
        this.loaded = true
        this.syncLocationTracking()
      } catch (error) {
        if (!options.preserveOnError) {
          this.error = error && error.message ? error.message : '请检查网络后重试。'
        }
      } finally {
        this.loading = false
      }
    },
    syncLocationTracking() {
      if (this.isAvailable && this.activeCount > 0) this.startLocationTracking()
      else this.stopLocationTracking()
    },
    startLocationTracking() {
      if (this.locationTracking) return
      this.locationTracking = true
      this.locationError = ''
      this._locationHandler = location => this.reportLocation(location)
      // #ifdef MP-WEIXIN
      if (typeof wx !== 'undefined' && wx.onLocationChange) {
        wx.onLocationChange(this._locationHandler)
        const onReady = () => this.captureLocation()
        if (wx.startLocationUpdateBackground) {
          wx.startLocationUpdateBackground({ type: 'gcj02', success: onReady, fail: () => wx.startLocationUpdate({ type: 'gcj02', success: onReady, fail: () => this.startLocationPolling() }) })
        } else {
          wx.startLocationUpdate({ type: 'gcj02', success: onReady, fail: () => this.startLocationPolling() })
        }
        return
      }
      // #endif
      this.startLocationPolling()
    },
    startLocationPolling() {
      this.captureLocation()
      const seconds = Math.max(5, Number(this.deliveryConfig && this.deliveryConfig.locationReportIntervalSeconds) || 15)
      clearInterval(this._locationTimer)
      this._locationTimer = setInterval(() => this.captureLocation(), seconds * 1000)
    },
    captureLocation() {
      uni.getLocation({
        type: 'gcj02',
        isHighAccuracy: true,
        success: location => this.reportLocation(location),
        fail: () => { this.locationError = '定位未授权，请在设置中开启定位' }
      })
    },
    async reportLocation(location) {
      if (!this.locationTracking || !location) return
      const now = Date.now()
      const interval = Math.max(5, Number(this.deliveryConfig && this.deliveryConfig.locationReportIntervalSeconds) || 15) * 1000
      if (this._lastLocationReportAt && now - this._lastLocationReportAt < interval) return
      const latitude = Number(location.latitude)
      const longitude = Number(location.longitude)
      if (!Number.isFinite(latitude) || !Number.isFinite(longitude)) return
      this._lastLocationReportAt = now
      try {
        await updateRiderLocation({
          latitude, longitude,
          accuracy: Number.isFinite(Number(location.accuracy)) ? Number(location.accuracy) : null,
          speed: Number.isFinite(Number(location.speed)) && Number(location.speed) >= 0 ? Number(location.speed) : null,
          heading: Number.isFinite(Number(location.horizontalAccuracy)) ? null : null
        })
        this.locationError = ''
      } catch (error) {
        this.locationError = error && error.message ? error.message : '位置同步失败'
      }
    },
    stopLocationTracking() {
      this.locationTracking = false
      clearInterval(this._locationTimer)
      this._locationTimer = null
      // #ifdef MP-WEIXIN
      if (typeof wx !== 'undefined') {
        if (this._locationHandler && wx.offLocationChange) wx.offLocationChange(this._locationHandler)
        if (wx.stopLocationUpdate) wx.stopLocationUpdate()
      }
      // #endif
      this._locationHandler = null
      this._lastLocationReportAt = 0
    },
    logout() {
      uni.removeStorageSync(TOKEN_KEY)
      uni.removeStorageSync(RIDER_USER_KEY)
      uni.reLaunch({ url: '/pages/login/login' })
    },
    openIncome() {
      uni.navigateTo({ url: '/pages/income/income' })
    },
    statusText(order) {
      return STATUS_LABELS[order.deliveryStatus] || '状态待同步'
    },
    scheduleText(order) {
      if (order.fulfillmentType !== 'scheduled_delivery') return '尽快送达'
      const date = order.deliveryDate || '日期待确认'
      const start = order.deliverySlotStart || ''
      const end = order.deliverySlotEnd || ''
      return start && end ? `${date}  ${start} - ${end}` : date
    },
    formatTime(value) {
      if (!value) return '下单时间待同步'
      return String(value).replace('T', ' ').slice(5, 16)
    },
    maskedPhone(value) {
      const phone = String(value || '')
      return phone.length === 11 ? `${phone.slice(0, 3)}****${phone.slice(-4)}` : (phone || '未留电话')
    },
    money(value) {
      return Number(value || 0).toFixed(2)
    },
    nextAction(order) {
      if (order.deliveryStatus === 'awaiting_assignment') return { key: 'accept', label: '接单' }
      if (order.deliveryStatus === 'accepted') return { key: 'arrive-store', label: '我已到店' }
      if (order.deliveryStatus === 'arrived_store') return { key: 'pickup', label: '确认已取货' }
      if (order.deliveryStatus === 'picked_up') return { key: 'deliver', label: '确认送达' }
      return null
    },
    callRecipient(phone) {
      uni.makePhoneCall({ phoneNumber: String(phone) })
    },
    openMap(order) {
      const latitude = Number(order.deliveryLatitude)
      const longitude = Number(order.deliveryLongitude)
      if (!Number.isFinite(latitude) || !Number.isFinite(longitude)) {
        uni.showToast({ title: '该订单没有有效定位', icon: 'none' })
        return
      }
      uni.openLocation({
        latitude,
        longitude,
        name: order.recipientName || '收货地址',
        address: order.deliveryAddress || '',
        scale: 17
      })
    },
    confirmAction(order) {
      const action = this.nextAction(order)
      if (!action || this.busyOrderId) return
      if (action.key === 'accept' && !this.isAvailable) {
        uni.showToast({ title: '请先开启接单状态', icon: 'none' })
        return
      }
      if (action.key === 'accept') {
        this.executeAction(order, action)
        return
      }

      const prompt = action.key === 'arrive-store' ? '确认已到达取货门店？买家会看到骑手已到店。'
        : action.key === 'pickup' ? '确认已从门店取到该订单？' : '确认订单已送达收货人？'
      uni.showModal({
        title: '确认配送进度',
        content: prompt,
        confirmText: '确认',
        cancelText: '取消',
        success: result => {
          if (result && result.confirm) this.executeAction(order, action)
        },
        fail: () => uni.showToast({ title: '确认窗口打开失败，请重试', icon: 'none' })
      })
    },
    async executeAction(order, action) {
      if (!action || this.busyOrderId) return
      this.busyOrderId = order.orderId
      try {
        let response
        if (action.key === 'accept') response = await acceptOrder(order.orderId)
        if (action.key === 'arrive-store') response = await arriveStoreOrder(order.orderId)
        if (action.key === 'pickup') response = await pickupOrder(order.orderId)
        if (action.key === 'deliver') response = await deliverOrder(order.orderId)
        this.applyActionResult(order, action, response && response.data)
        uni.showToast({ title: action.key === 'accept' ? '接单成功' : action.key === 'arrive-store' ? '已通知买家骑手到店' : '配送状态已更新', icon: 'success' })
        await this.load({ preserveOnError: true })
      } catch (error) {
        uni.showToast({ title: error.message || '操作失败，请刷新订单状态', icon: 'none' })
        await this.load({ preserveOnError: true })
      } finally {
        this.busyOrderId = ''
      }
    },
    applyActionResult(order, action, data) {
      const status = (data && data.deliveryStatus) || {
        accept: 'accepted',
        'arrive-store': 'arrived_store',
        pickup: 'picked_up',
        deliver: 'delivered'
      }[action.key]
      if (!status) return

      const now = new Date()
      const timestamp = `${now.getFullYear()}-${String(now.getMonth() + 1).padStart(2, '0')}-${String(now.getDate()).padStart(2, '0')} ${String(now.getHours()).padStart(2, '0')}:${String(now.getMinutes()).padStart(2, '0')}:${String(now.getSeconds()).padStart(2, '0')}`
      order.deliveryStatus = status
      if (status === 'accepted') order.riderAcceptedAt = timestamp
      if (status === 'picked_up') order.riderPickedUpAt = timestamp
      if (status === 'delivered') {
        order.deliveredAt = timestamp
        order.status = 'completed'
        this.syncLocationTracking()
      }
    }
  }
}
</script>

<style scoped>
.page{min-height:100vh;background:#f6f7f8;color:#232323;box-sizing:border-box;padding-bottom:calc(112rpx + env(safe-area-inset-bottom))}.hero{padding:calc(24rpx + env(safe-area-inset-top)) 30rpx 28rpx;background:#d93636;color:#fff;border-radius:0 0 24rpx 24rpx;box-shadow:0 8rpx 22rpx rgba(153,27,27,.2)}.hero-top,.hero-status,.hero-stats,.task-topline,.order-number-row,.schedule-row,.recipient-row,.task-footer{display:flex;align-items:center;justify-content:space-between}.brand-lockup{display:flex;align-items:center;gap:14rpx}.logo-mark{width:68rpx;height:68rpx;border-radius:18rpx;background:#fff}.brand{display:block;font-size:31rpx;font-weight:750;line-height:1.1}.brand-subtitle{display:block;margin-top:7rpx;color:rgba(255,255,255,.78);font-size:19rpx}.hero-actions{display:flex;gap:10rpx}.hero-action{display:flex;align-items:center;justify-content:center;width:60rpx;height:60rpx;margin:0;padding:0;border:1rpx solid rgba(255,255,255,.3);border-radius:18rpx;background:rgba(255,255,255,.12);color:#fff;font-size:32rpx;line-height:1}.hero-action::after{border:0}.hero-action[disabled]{opacity:.6}.spinning{display:inline-block;animation:spin .8s linear infinite}.hero-status{align-items:flex-start;margin-top:32rpx}.hero-kicker{display:block;color:rgba(255,255,255,.78);font-size:19rpx}.hero-title{display:block;margin-top:7rpx;font-size:38rpx;font-weight:750;line-height:1.15}.hero-copy{display:block;margin-top:8rpx;color:rgba(255,255,255,.82);font-size:19rpx}.availability-toggle{position:relative;width:88rpx;height:50rpx;margin-top:16rpx;border-radius:28rpx;background:rgba(0,0,0,.2);transition:background .2s}.availability-toggle.active{background:#fff}.toggle-thumb{position:absolute;top:5rpx;left:5rpx;width:40rpx;height:40rpx;border-radius:50%;background:#fff;box-shadow:0 3rpx 8rpx rgba(0,0,0,.2);transition:transform .2s}.availability-toggle.active .toggle-thumb{transform:translateX(38rpx);background:#d93636}.hero-stats{margin-top:27rpx;padding:19rpx 4rpx 0;border-top:1rpx solid rgba(255,255,255,.25)}.hero-stat{flex:1;display:flex;flex-direction:column;align-items:center;gap:5rpx}.hero-stat-value{font-size:32rpx;font-weight:750}.hero-stat-label{color:rgba(255,255,255,.8);font-size:18rpx}.hero-stat-divider{width:1rpx;height:42rpx;background:rgba(255,255,255,.28)}.content{padding:20rpx 26rpx 0}.quick-menu{overflow:hidden;border:1rpx solid #e7e7e7;border-radius:13rpx;background:#fff;box-shadow:0 5rpx 16rpx rgba(0,0,0,.04)}.quick-row{display:flex;align-items:center;min-height:76rpx;padding:0 18rpx;border-bottom:1rpx solid #ededed}.quick-row:last-child{border-bottom:0}.quick-icon{display:flex;align-items:center;justify-content:center;width:38rpx;height:38rpx;margin-right:14rpx;border-radius:8rpx;background:#fff0f0;color:#d93636;font-size:23rpx;font-weight:700}.quick-label{flex:1;color:#3b3b3b;font-size:23rpx}.quick-count,.quick-rating{margin-right:12rpx;color:#686868;font-size:21rpx}.quick-rating{color:#d93636;font-weight:700}.quick-hint{margin-right:12rpx;color:#969696;font-size:19rpx}.quick-arrow{color:#a6a6a6;font-size:30rpx;line-height:1}.mode-strip{display:flex;align-items:center;gap:12rpx;margin-top:18rpx;padding:17rpx;border:1rpx solid #f1d6d6;border-radius:13rpx;background:#fff}.mode-icon{display:flex;align-items:center;justify-content:center;width:50rpx;height:50rpx;border-radius:14rpx;background:#fff0f0;color:#d93636;font-size:29rpx;font-weight:700}.mode-copy{min-width:0;flex:1}.mode-title{display:block;color:#441f1f;font-size:23rpx;font-weight:700}.mode-detail{display:block;margin-top:5rpx;color:#8a7777;font-size:17rpx;line-height:1.4}.sync-state{display:flex;align-items:center;gap:7rpx;flex-shrink:0;max-width:145rpx}.location-dot{flex-shrink:0;width:10rpx;height:10rpx;border-radius:50%;background:#b7b7b7}.location-dot.online{background:#d93636;box-shadow:0 0 0 5rpx rgba(217,54,54,.12)}.update-time{overflow:hidden;color:#8a7777;font-size:16rpx;text-overflow:ellipsis;white-space:nowrap}.section-heading{display:flex;align-items:center;justify-content:space-between;margin:28rpx 2rpx 13rpx}.section-title{font-size:29rpx;font-weight:750}.section-link{color:#d93636;font-size:20rpx}.filter-bar{display:flex;gap:10rpx;overflow-x:auto;white-space:nowrap;padding-bottom:17rpx}.filter-option{display:flex;align-items:center;gap:7rpx;flex-shrink:0;padding:12rpx 18rpx;border:1rpx solid #e2e2e2;border-radius:9rpx;background:#fff;color:#666;font-size:21rpx}.filter-option.selected{border-color:#d93636;background:#d93636;color:#fff}.filter-count{min-width:25rpx;height:25rpx;padding:0 5rpx;border-radius:20rpx;background:rgba(255,255,255,.23);font-size:16rpx;line-height:25rpx;text-align:center}.task-card{margin-bottom:16rpx;padding:22rpx;border:1rpx solid #e8e8e8;border-radius:13rpx;background:#fff;box-shadow:0 4rpx 13rpx rgba(0,0,0,.035)}.task-kind{display:flex;align-items:center;gap:9rpx;font-size:22rpx;font-weight:700}.kind-mark{display:flex;align-items:center;justify-content:center;width:36rpx;height:36rpx;border-radius:8rpx;font-size:19rpx}.kind-mark.instant{background:#fff0e0;color:#b86115}.kind-mark.scheduled{background:#eaf2ff;color:#356aa7}.status-pill{padding:7rpx 12rpx;border-radius:6rpx;background:#f1f1f1;color:#666;font-size:18rpx}.status-awaiting_assignment{background:#fff0e0;color:#b86115}.status-accepted{background:#eaf2ff;color:#356aa7}.status-arrived_store{background:#f2edff;color:#754bb0}.status-picked_up{background:#e9f6ed;color:#28794f}.status-delivered{background:#f1f1f1;color:#666}.order-number-row{margin-top:18rpx;padding-bottom:14rpx;border-bottom:1rpx solid #ededed}.order-number{font-size:20rpx;color:#666}.order-time{font-size:18rpx;color:#999}.schedule-row{justify-content:flex-start;gap:16rpx;padding:15rpx 0}.schedule-label,.address-label{flex-shrink:0;color:#909090;font-size:19rpx}.schedule-value{color:#3b3b3b;font-size:20rpx;font-weight:650}.address-block{display:flex;gap:13rpx;padding:16rpx 0;border-top:1rpx solid #ededed;border-bottom:1rpx solid #ededed}.address-dot{flex-shrink:0;width:14rpx;height:14rpx;margin:7rpx 5rpx 0;border:4rpx solid #d93636;border-radius:50%;box-sizing:border-box}.address-content{min-width:0}.address-label{display:block;margin-bottom:6rpx}.address-text{display:block;color:#282828;font-size:24rpx;font-weight:650;line-height:1.45;word-break:break-word}.recipient-row{padding:14rpx 0 12rpx}.recipient-info{display:flex;align-items:center;gap:14rpx;min-width:0}.recipient-name{font-size:21rpx;font-weight:650}.recipient-phone{font-size:20rpx;color:#777}.contact-button,.map-button{flex-shrink:0;height:50rpx;margin:0;padding:0 15rpx;border:1rpx solid #e1e1e1;border-radius:8rpx;background:#fff;color:#444;font-size:19rpx;line-height:48rpx}.contact-button::after,.map-button::after,.primary-button::after,.outline-button::after{border:0}.task-footer{padding:14rpx 0;border-top:1rpx solid #ededed}.order-total{color:#777;font-size:18rpx}.price{margin-left:7rpx;color:#333;font-size:22rpx;font-weight:750}.no-map{color:#aaa;font-size:18rpx}.map-button{border-color:#f0cccc;color:#d93636}.primary-button{width:100%;height:73rpx;margin:14rpx 0 0;border-radius:9rpx;background:#d93636;color:#fff;font-size:24rpx;font-weight:700;line-height:73rpx}.primary-button[disabled]{opacity:.55}.completed-note{display:flex;align-items:center;justify-content:center;gap:8rpx;margin-top:15rpx;padding:13rpx;border-radius:8rpx;background:#f4f4f4;color:#777;font-size:20rpx}.completed-check{color:#2d8a51;font-size:23rpx}.state-panel{display:flex;flex-direction:column;align-items:center;justify-content:center;min-height:410rpx;padding:28rpx;text-align:center}.empty-mark{display:flex;align-items:center;justify-content:center;width:74rpx;height:74rpx;margin-bottom:18rpx;border-radius:50%;background:#fff0f0;color:#d93636;font-size:40rpx}.state-title{font-size:26rpx;font-weight:650}.state-copy{max-width:540rpx;margin-top:9rpx;color:#888;font-size:21rpx;line-height:1.6}.error-actions{display:flex;align-items:center;gap:11rpx}.outline-button{height:60rpx;margin-top:21rpx;padding:0 23rpx;border:1rpx solid #ddd;border-radius:8rpx;background:#fff;color:#444;font-size:21rpx;line-height:58rpx}.loader{width:40rpx;height:40rpx;margin-bottom:19rpx;border:4rpx solid #eee;border-top-color:#d93636;border-radius:50%;animation:spin .8s linear infinite}.bottom-nav{position:fixed;right:0;bottom:0;left:0;z-index:5;display:flex;justify-content:space-around;padding:13rpx 18rpx calc(13rpx + env(safe-area-inset-bottom));border-top:1rpx solid #e6e6e6;background:rgba(255,255,255,.98);box-shadow:0 -4rpx 16rpx rgba(0,0,0,.06)}.nav-item{display:flex;flex-direction:column;align-items:center;gap:5rpx;min-width:98rpx;color:#999;font-size:17rpx}.nav-item.active{color:#d93636;font-weight:700}.nav-icon{font-size:28rpx;line-height:1}.bottom-safe-space{height:18rpx}@keyframes spin{to{transform:rotate(360deg)}}
</style>

<style scoped>
.hero-top{gap:12rpx;min-width:0}
.brand-lockup{min-width:0;flex:1}
.brand-copy{min-width:0;flex:1}
.brand-line{display:flex;align-items:center;gap:12rpx;min-width:0;white-space:nowrap}
.brand{flex:0 1 auto;overflow:hidden;white-space:nowrap;text-overflow:ellipsis}
.hero-actions{display:flex;align-items:center;flex:0 0 auto;gap:8rpx;margin-left:0}
.hero-action{width:52rpx;height:52rpx;border-radius:15rpx;font-size:28rpx}
.logo-mark,.logo-fallback{flex-shrink:0;width:68rpx;height:68rpx;border-radius:18rpx;background:#fff}
.logo-fallback{display:flex;align-items:center;justify-content:center;color:#d93636;font-size:40rpx;font-weight:800}

@media screen and (max-width: 360px) {
  .brand-line{gap:8rpx}
  .brand{font-size:28rpx}
  .hero-action{width:46rpx;height:46rpx;font-size:25rpx}
}
</style>

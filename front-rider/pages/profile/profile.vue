<template>
  <view class="page">
    <view class="app-bar" :style="{ paddingRight: appBarRightPadding }">
      <button class="back-button" aria-label="返回" @click="back">‹</button>
      <text class="title">个人中心</text>
      <button class="save-button" :disabled="saving" @click="save()">{{ saving ? '保存中' : '保存' }}</button>
    </view>

    <view v-if="error" class="state-panel">
      <text class="state-title">资料加载失败</text>
      <text class="state-copy">{{ error }}</text>
      <button class="outline-button" @click="loadProfile">重新加载</button>
    </view>

    <template v-else>
      <view class="profile-panel">
        <view class="avatar-row" @click="chooseAvatar">
          <image class="avatar" :src="displayAvatar" mode="aspectFill" />
          <view class="avatar-copy"><text class="row-label">头像</text><text class="row-hint">首次使用请选微信头像</text></view>
          <!-- #ifdef MP-WEIXIN -->
          <button class="avatar-choice" open-type="chooseAvatar" @click.stop @chooseavatar="handleWechatAvatar">微信头像</button>
          <!-- #endif -->
          <text class="arrow">›</text>
        </view>

        <view class="field-row nickname-row">
          <text class="row-label">昵称</text>
          <input
            :value="nickname"
            class="nickname-input"
            type="nickname"
            maxlength="20"
            placeholder="点击填写微信昵称"
            confirm-type="done"
            cursor-spacing="24"
            @input="handleNicknameInput"
            @confirm="confirmNickname"
          />
        </view>
        <view class="nickname-preview"><text>当前输入：{{ nickname || '未填写' }}</text><text v-if="needsInitialProfile" class="first-profile-hint">首次登录请确认头像和昵称</text></view>

        <view class="field-row readonly-row">
          <text class="row-label">登录手机号</text>
          <text class="readonly-value">{{ profile.phone || riderUser.phone || '已绑定手机号' }}</text>
        </view>
      </view>

      <button class="profile-save-button" :disabled="saving" @click="save()">{{ saving ? '保存中…' : '保存昵称和头像' }}</button>
      <view class="profile-tip">昵称和头像只会修改当前登录的骑手账号，不会影响其他账号。昵称最多20个字符。</view>
      <button class="logout-button" @click="logout">退出当前账号</button>
    </template>
    <view class="safe-bottom"></view>
  </view>
</template>

<script>
import { getUserProfile, updateUserNickname, updateUserAvatar, TOKEN_KEY, RIDER_USER_KEY } from '@/api/index.js'
import riderLogo from '@/static/images/kuaintu-rider-logo.png'

export default {
  data: () => ({
    riderLogo,
    profile: {},
    riderUser: {},
    nickname: '',
    needsInitialProfile: false,
    avatar: '',
    avatarPath: '',
    avatarPreview: '',
    pendingAvatar: '',
    appBarRightPadding: '190rpx',
    loading: false,
    saving: false,
    error: ''
  }),
  computed: {
    displayAvatar() {
      // 微信小程序不能稳定把 data:image... 直接作为 image src；加载后会
      // 先落成本地文件，再使用本地路径显示。
      if (this.avatarPreview || this.avatarPath) return this.avatarPreview || this.avatarPath
      return this.isDataAvatar(this.avatar) ? this.riderLogo : (this.avatar || this.riderLogo)
    }
  },
  onShow() {
    this.riderUser = uni.getStorageSync(RIDER_USER_KEY) || {}
    if (!uni.getStorageSync(TOKEN_KEY)) {
      uni.reLaunch({ url: '/pages/login/login' })
      return
    }
    this.loadProfile()
  },
  onLoad() {
    this.measureMenuButton()
  },
  onPullDownRefresh() {
    this.loadProfile().finally(() => uni.stopPullDownRefresh())
  },
  methods: {
    async loadProfile() {
      if (this.loading) return
      this.loading = true
      this.error = ''
      try {
        const response = await getUserProfile()
        this.profile = response.data || {}
        this.needsInitialProfile = !String(this.profile.nickname || '').trim()
        // 服务端为空时必须保持空白，不能把登录缓存里的旧昵称当成当前草稿。
        const serverNickname = String(this.profile.nickname || '').trim()
        this.nickname = serverNickname === '[object Object]' ? '' : serverNickname
        this.avatar = this.profile.avatar || this.riderUser.avatar || ''
        this.avatarPath = ''
        await this.materializeAvatar(this.avatar)
        // 用服务端最新资料回写本地缓存，首页和个人中心不会继续显示登录时的旧值。
        this.riderUser = { ...this.riderUser, nickname: this.nickname, avatar: this.avatar }
        uni.setStorageSync(RIDER_USER_KEY, this.riderUser)
        this.avatarPreview = ''
        this.pendingAvatar = ''
      } catch (error) {
        this.error = error.message || '请检查网络后重试'
      } finally {
        this.loading = false
      }
    },
    back() {
      uni.navigateBack({ fail: () => uni.reLaunch({ url: '/pages/orders/orders' }) })
    },
    handleNicknameInput(event) {
      this.nickname = String(event && event.detail && event.detail.value || '')
    },
    confirmNickname(event) {
      const value = event && event.detail && event.detail.value
      if (typeof value === 'string') this.nickname = value
      this.save(typeof value === 'string' ? value : this.nickname)
    },
    measureMenuButton() {
      // 自定义导航栏必须避开微信右上角原生胶囊，按设备实际位置计算，兼容不同机型。
      // #ifdef MP-WEIXIN
      try {
        const rect = wx.getMenuButtonBoundingClientRect && wx.getMenuButtonBoundingClientRect()
        const system = uni.getSystemInfoSync()
        if (rect && system && system.windowWidth) {
          const rightPaddingPx = Math.max(88, system.windowWidth - rect.left + 12)
          this.appBarRightPadding = `${Math.ceil(rightPaddingPx * 750 / system.windowWidth)}rpx`
        }
      } catch (_) {}
      // #endif
    },
    async chooseAvatar() {
      try {
        const result = await new Promise((resolve, reject) => {
          uni.chooseImage({ count: 1, sizeType: ['compressed'], sourceType: ['album', 'camera'], success: resolve, fail: reject })
        })
        const filePath = result.tempFilePaths && result.tempFilePaths[0]
        const file = result.tempFiles && result.tempFiles[0] && result.tempFiles[0].file
        if (!filePath) throw new Error('没有读取到图片')
        const compressed = await this.prepareAvatar(filePath, file)
        this.avatarPreview = compressed.path
        this.pendingAvatar = compressed.data
        uni.showToast({ title: '头像已选择，点击保存生效', icon: 'none' })
      } catch (error) {
        if (error && error.errMsg && /cancel/i.test(error.errMsg)) return
        uni.showToast({ title: error.message || '头像读取失败', icon: 'none' })
      }
    },
    async handleWechatAvatar(event) {
      const filePath = event && event.detail && event.detail.avatarUrl
      if (!filePath) return
      try {
        const compressed = await this.prepareAvatar(filePath, null)
        this.avatarPreview = compressed.path
        this.pendingAvatar = compressed.data
      } catch (error) {
        uni.showToast({ title: error.message || '微信头像读取失败', icon: 'none' })
      }
    },
    async prepareAvatar(filePath, file) {
      let currentPath = filePath
      let data = ''
      for (const quality of [70, 55, 40]) {
        currentPath = await this.compressImage(currentPath, quality)
        data = await this.readImageAsDataUri(currentPath, currentPath === filePath ? file : null)
        const byteLength = unescape(encodeURIComponent(data)).length
        if (byteLength <= 59000) return { path: currentPath, data }
      }
      throw new Error('图片太大，请选择更小的图片')
    },
    isDataAvatar(value) {
      return /^data:image\/(jpeg|png|webp);base64,/i.test(String(value || ''))
    },
    materializeAvatar(value) {
      const avatar = String(value || '')
      if (!avatar) {
        this.avatarPath = ''
        return Promise.resolve()
      }
      if (!this.isDataAvatar(avatar)) {
        this.avatarPath = avatar
        return Promise.resolve()
      }
      // #ifdef MP-WEIXIN
      return new Promise(resolve => {
        try {
          const match = avatar.match(/^data:image\/(jpeg|png|webp);base64,(.+)$/i)
          const fs = wx.getFileSystemManager && wx.getFileSystemManager()
          const root = wx.env && wx.env.USER_DATA_PATH
          if (!match || !fs || !root) {
            this.avatarPath = ''
            resolve()
            return
          }
          const filePath = `${root}/kuaintu-rider-avatar.${match[1].toLowerCase()}`
          fs.writeFile({
            filePath,
            data: match[2],
            encoding: 'base64',
            success: () => { this.avatarPath = filePath; resolve() },
            fail: () => { this.avatarPath = ''; resolve() }
          })
        } catch (_) {
          this.avatarPath = ''
          resolve()
        }
      })
      // #endif
      // #ifndef MP-WEIXIN
      this.avatarPath = avatar
      return Promise.resolve()
      // #endif
    },
    compressImage(filePath, quality) {
      return new Promise(resolve => {
        // #ifdef MP-WEIXIN
        if (typeof uni.compressImage !== 'function') {
          resolve(filePath)
          return
        }
        uni.compressImage({
          src: filePath,
          quality,
          compressedWidth: 160,
          compressedHeight: 160,
          success: result => resolve(result.tempFilePath || filePath),
          fail: () => resolve(filePath)
        })
        // #endif
        // #ifndef MP-WEIXIN
        resolve(filePath)
        // #endif
      })
    },
    readImageAsDataUri(filePath, file) {
      return new Promise((resolve, reject) => {
        // #ifdef MP-WEIXIN
        const fs = wx.getFileSystemManager && wx.getFileSystemManager()
        if (!fs) return reject(new Error('当前微信版本不支持读取头像'))
        fs.readFile({
          filePath,
          encoding: 'base64',
          success: result => resolve(`data:image/jpeg;base64,${result.data}`),
          fail: () => reject(new Error('头像读取失败，请重新选择'))
        })
        // #endif
        // #ifndef MP-WEIXIN
        if (file && typeof FileReader !== 'undefined') {
          const reader = new FileReader()
          reader.onload = () => resolve(String(reader.result || ''))
          reader.onerror = () => reject(new Error('头像读取失败，请重新选择'))
          reader.readAsDataURL(file)
          return
        }
        reject(new Error('请在微信小程序内选择头像'))
        // #endif
      })
    },
    async save(inputValue) {
      // 点击按钮时框架会传入点击事件；只有输入框确认事件显式传来的字符串才可作为昵称。
      const rawNickname = typeof inputValue === 'string' ? inputValue : this.nickname
      const nextNickname = String(rawNickname || '').trim()
      if (!nextNickname) {
        uni.showToast({ title: '请输入昵称', icon: 'none' })
        return
      }
      if (nextNickname === '[object Object]') {
        uni.showToast({ title: '昵称内容无效，请重新输入', icon: 'none' })
        return
      }
      if (Array.from(nextNickname).length > 20) {
        uni.showToast({ title: '昵称最多20个字符', icon: 'none' })
        return
      }
      if (this.saving) return
      this.saving = true
      let nicknameSaved = false
      try {
        const nicknameResponse = await updateUserNickname(nextNickname)
        const savedNickname = String(nicknameResponse.data && nicknameResponse.data.nickname || '').trim()
        if (savedNickname !== nextNickname) throw new Error('昵称保存结果不一致，请重试')
        nicknameSaved = true

        // 昵称接口已确认成功，先更新当前页面和缓存；头像上传失败不能掩盖昵称已保存。
        const user = { ...this.riderUser, nickname: savedNickname }
        this.riderUser = user
        this.nickname = savedNickname
        uni.setStorageSync(RIDER_USER_KEY, user)

        let avatar = this.avatar
        if (this.pendingAvatar) {
          const avatarResponse = await updateUserAvatar(this.pendingAvatar)
          avatar = avatarResponse.data && avatarResponse.data.avatar ? avatarResponse.data.avatar : this.pendingAvatar
        }
        this.avatar = avatar
        this.avatarPath = ''
        await this.materializeAvatar(avatar)
        Object.assign(user, { avatar })
        uni.setStorageSync(RIDER_USER_KEY, user)
        this.riderUser = user
        this.avatar = avatar
        this.avatarPreview = ''
        this.pendingAvatar = ''
        this.profile = { ...this.profile, nickname: savedNickname, avatar }
        uni.showToast({ title: `昵称已保存：${savedNickname}`, icon: 'success' })
        if (this.needsInitialProfile) {
          setTimeout(() => uni.reLaunch({ url: '/pages/orders/orders' }), 500)
        }
      } catch (error) {
        const message = nicknameSaved
          ? `昵称已保存，但头像未保存：${error.message || '请重试'}`
          : (error.message || '昵称保存失败，请重试')
        uni.showToast({ title: message, icon: 'none', duration: 3000 })
      } finally {
        this.saving = false
      }
    },
    logout() {
      uni.removeStorageSync(TOKEN_KEY)
      uni.removeStorageSync(RIDER_USER_KEY)
      uni.reLaunch({ url: '/pages/login/login' })
    }
  }
}
</script>

<style scoped>
.page{min-height:100vh;background:#f6f7f8;color:#252525;box-sizing:border-box;padding:calc(24rpx + env(safe-area-inset-top)) 28rpx 0}.app-bar{display:grid;grid-template-columns:70rpx minmax(0,1fr) 90rpx;align-items:center;box-sizing:border-box;padding-bottom:28rpx}.title{min-width:0;text-align:center;font-size:32rpx;font-weight:750}.back-button,.save-button{display:flex;align-items:center;justify-content:center;height:64rpx;margin:0;padding:0;border:0;background:transparent;line-height:1}.back-button{width:64rpx;color:#444;font-size:48rpx}.save-button{width:90rpx;color:#d93636;font-size:24rpx;font-weight:700}.back-button::after,.save-button::after,.profile-save-button::after,.outline-button::after,.logout-button::after{border:0}.save-button[disabled],.profile-save-button[disabled]{opacity:.5}.profile-panel{overflow:hidden;border:1rpx solid #e5e5e5;border-radius:14rpx;background:#fff;box-shadow:0 5rpx 18rpx rgba(0,0,0,.035)}.avatar-row,.field-row{display:flex;align-items:center;min-height:104rpx;padding:0 24rpx;border-bottom:1rpx solid #ededed}.avatar-row:last-child,.field-row:last-child{border-bottom:0}.avatar{flex-shrink:0;width:76rpx;height:76rpx;border-radius:20rpx;background:#fff0f0}.avatar-copy{min-width:0;flex:1;margin-left:18rpx}.row-label{display:block;color:#333;font-size:24rpx;font-weight:650}.row-hint{display:block;margin-top:6rpx;color:#999;font-size:19rpx}.arrow{flex-shrink:0;color:#aaa;font-size:34rpx}.field-row{min-height:88rpx}.field-row>.row-label{width:180rpx;flex-shrink:0}.nickname-input{display:block;min-width:0;flex:1;height:70rpx;padding:0 6rpx;border-bottom:2rpx solid #f0cccc;color:#333;font-size:24rpx;text-align:right}.nickname-input::placeholder{color:#aaa}.nickname-preview{padding:8rpx 24rpx 14rpx;color:#888;font-size:20rpx}.readonly-value{min-width:0;flex:1;color:#888;font-size:22rpx;text-align:right}.profile-save-button{width:100%;height:82rpx;margin-top:22rpx;border-radius:10rpx;background:#d93636;color:#fff;font-size:25rpx;font-weight:700;line-height:82rpx}.profile-tip{margin:18rpx 5rpx;color:#888;font-size:20rpx;line-height:1.6}.logout-button{width:100%;height:76rpx;margin-top:30rpx;border:1rpx solid #f0cccc;border-radius:10rpx;background:#fff;color:#d93636;font-size:24rpx;line-height:74rpx}.state-panel{display:flex;min-height:560rpx;flex-direction:column;align-items:center;justify-content:center;text-align:center}.state-title{font-size:27rpx;font-weight:700}.state-copy{margin-top:10rpx;color:#888;font-size:22rpx}.outline-button{height:62rpx;margin-top:22rpx;padding:0 24rpx;border:1rpx solid #ddd;border-radius:8rpx;background:#fff;color:#444;font-size:22rpx;line-height:60rpx}.safe-bottom{height:calc(30rpx + env(safe-area-inset-bottom))}
.avatar-choice{flex-shrink:0;margin:0 10rpx 0 0;padding:0 12rpx;height:52rpx;border:1rpx solid #eed0d0;border-radius:8rpx;background:#fff7f7;color:#c83232;font-size:18rpx;line-height:50rpx}.avatar-choice::after{border:0}.nickname-preview{display:flex;justify-content:space-between;gap:12rpx;padding:8rpx 24rpx 14rpx;color:#888;font-size:20rpx}.first-profile-hint{color:#c83232}
</style>

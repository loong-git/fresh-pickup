import { BASE_URL } from './config.js'

const TOKEN_KEY = 'rider_token'
const RIDER_USER_KEY = 'rider_user'
function request(options) {
  return new Promise((resolve, reject) => {
    const token = uni.getStorageSync(TOKEN_KEY)
    uni.request({
      ...options,
      url: BASE_URL + options.url,
      timeout: options.method === 'GET' ? 10000 : 20000,
      header: { ...(options.header || {}), ...(token ? { Authorization: 'Bearer ' + token } : {}) },
      success: (res) => {
        const body = res.data || {}
        if (body.code === 200) return resolve(body)
        if (body.code === 401) {
          uni.removeStorageSync(TOKEN_KEY)
          uni.reLaunch({ url: '/pages/login/login' })
        }
        reject({ code: body.code, message: body.message || '请求失败', data: body.data || null })
      },
      fail: () => reject({ code: -1, message: '网络异常，请稍后重试' })
    })
  })
}
export function sendCode(phone) { return request({ url: '/api/auth/send-code', method: 'POST', data: { phone } }) }
export function login(phone, code) { return request({ url: '/api/auth/login', method: 'POST', data: { phone, code } }) }
export function registerRider(phone, code, password) {
  return request({ url: '/api/auth/rider-register', method: 'POST', data: { phone, code, password } })
}
export function loginPassword(phone, password) {
  return request({ url: '/api/auth/login-password', method: 'POST', data: { phone, password } })
}
export function riderWechatLogin(code, phoneCode) {
  return request({ url: '/api/auth/rider-wechat-login', method: 'POST', data: { code, phoneCode } })
}
export function getOrders() { return request({ url: '/api/rider/orders', method: 'GET', data: { page: 1, size: 50 } }) }
export function getRiderConfig() { return request({ url: '/api/rider/config', method: 'GET' }) }
export function updateRiderLocation(point) { return request({ url: '/api/rider/location', method: 'POST', data: point }) }
export function acceptOrder(id) { return request({ url: `/api/rider/orders/${id}/accept`, method: 'POST' }) }
export function arriveStoreOrder(id) { return request({ url: `/api/rider/orders/${id}/arrive-store`, method: 'POST' }) }
export function pickupOrder(id) { return request({ url: `/api/rider/orders/${id}/pickup`, method: 'POST' }) }
export function deliverOrder(id) { return request({ url: `/api/rider/orders/${id}/deliver`, method: 'POST' }) }
export function getUserProfile() { return request({ url: '/api/user/me', method: 'GET' }) }
export function updateUserNickname(nickname) { return request({ url: '/api/user/nickname', method: 'POST', data: { nickname } }) }
export function updateUserAvatar(avatar) { return request({ url: '/api/user/avatar', method: 'POST', data: { avatar } }) }
export function getRiderWallet() { return request({ url: '/api/rider/wallet', method: 'GET' }) }
export function getRiderIncomes(page = 1, size = 50) { return request({ url: '/api/rider/incomes', method: 'GET', data: { page, size } }) }
export function getRiderWithdrawals(page = 1, size = 50) { return request({ url: '/api/rider/withdrawals', method: 'GET', data: { page, size } }) }
export function createRiderWithdrawal(amount) { return request({ url: '/api/rider/withdrawals', method: 'POST', data: { amount } }) }
export function refreshRiderWithdrawal(id) { return request({ url: `/api/rider/withdrawals/${id}/refresh`, method: 'POST' }) }
export { TOKEN_KEY, RIDER_USER_KEY }

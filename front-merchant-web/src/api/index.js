// ==================== P12-3 商家网页版 API 请求封装（唯一网络出口） ====================
// 照 front-admin/src/api/index.js 的 request/handleEnvelope 结构：
//   - BASE_URL 固定 http://localhost:3001（不引 env）
//   - 统一信封 R{code,data,message}；HTTP 状态恒 200，业务码看 body.code
//   - 401 清 token + 跳登录；403 通知全局 handler 后原样 reject；网络/超时 code:-1
//   - 登录请求强制不带 Authorization
//   - 页面零裸 fetch、零自拼 BASE_URL
//
// 【必须用 http://localhost:5178 打开】后端 CORS 白名单只登记 localhost 形态。
export const BASE_URL = 'http://localhost:3001'

const TIMEOUT_QUERY = 10000
const TIMEOUT_SUBMIT = 20000

// 登录态 storage 键：独立键，不复用 front-merchant 的 merchant_token
export const TOKEN_STORAGE_KEY = 'merchant_web_token'

const MSG_UNAUTHORIZED = '请先登录'
const MSG_FORBIDDEN = '无权限访问'
const MSG_NETWORK = '网络异常'
const MSG_TIMEOUT = '请求超时，请稍后重试'

// ==================== 登录态读写（localStorage 唯一出口，全程守卫） ====================

export function getStoredToken() {
  try {
    const cached = localStorage.getItem(TOKEN_STORAGE_KEY)
    return typeof cached === 'string' ? cached : ''
  } catch (e) {
    return ''
  }
}

export function setStoredToken(token) {
  try {
    localStorage.setItem(TOKEN_STORAGE_KEY, token || '')
  } catch (e) {
    // 落盘失败只影响刷新后的登录态记忆
  }
}

export function clearStoredToken() {
  try {
    localStorage.removeItem(TOKEN_STORAGE_KEY)
  } catch (e) {
    // 存储异常静默
  }
}

// ==================== 401 / 403 全局回调注册器（api 不反向 import router） ====================
let unauthorizedHandler = null
export function setUnauthorizedHandler(fn) {
  unauthorizedHandler = typeof fn === 'function' ? fn : null
}

function goToLogin() {
  if (unauthorizedHandler) {
    try {
      unauthorizedHandler()
    } catch (e) {
      // 跳转回调异常不影响 reject 语义
    }
  }
}

let forbiddenHandler = null
export function setForbiddenHandler(fn) {
  forbiddenHandler = typeof fn === 'function' ? fn : null
}

function notifyForbidden(payload) {
  if (!forbiddenHandler) return
  try {
    forbiddenHandler(payload)
  } catch (e) {
    // 通知异常不影响 reject 语义
  }
}

// ==================== 退出登录 ====================
// 本期后端无登出端点（JWT 无状态），退出 = 清 token + 回登录页
export function logout() {
  clearStoredToken()
  goToLogin()
}

// ==================== 统一信封分流（本层唯一判定处） ====================
function handleEnvelope(res, resolve, reject, loginRequest) {
  const body = (res && res.data && typeof res.data === 'object') ? res.data : null
  const code = (body && body.code != null) ? Number(body.code) : (res ? Number(res.statusCode) : 0)
  const message = (body && typeof body.message === 'string' && body.message) ? body.message : ''
  const data = (body && body.data !== undefined) ? body.data : null

  if (code === 401) {
    if (loginRequest) {
      // 登录请求的 401 是业务失败，不清态不跳转，原样把 message/data 交登录页
      reject({ code: 401, message: message || MSG_UNAUTHORIZED, data })
      return
    }
    clearStoredToken()
    goToLogin()
    reject({ code: 401, message: message || MSG_UNAUTHORIZED })
    return
  }
  if (code === 403) {
    // 403 与 401 严格分流：通知全局出口后原样 reject
    notifyForbidden({ code: 403, message: message || MSG_FORBIDDEN, data })
    reject({ code: 403, message: message || MSG_FORBIDDEN, data })
    return
  }
  if (res && res.statusCode === 200 && body && code === 200) {
    resolve(body)
    return
  }
  reject({
    code: code || -1,
    message: message || '服务开小差了，请稍后重试',
    data
  })
}

/**
 * 登录锁倒计时的显示换算（≤60 秒走「N 秒」，>60 秒走「M 分 SS 秒」）。
 * 只换算单位，不产生新读数；非有限正数返回空串。
 */
export function waitDurationText(seconds) {
  const n = Number(seconds)
  if (!Number.isFinite(n) || n <= 0) return ''
  const c = Math.ceil(n)
  if (c <= 60) return c + ' 秒'
  return Math.floor(c / 60) + ' 分 ' + String(c % 60).padStart(2, '0') + ' 秒'
}

// 统一请求封装：登录请求强制不带 Authorization；其余读档挂 Bearer
function request(options) {
  const method = (options.method || 'GET').toUpperCase()
  const loginRequest = options.loginRequest === true
  const skipAuth = loginRequest || options.anonymous === true
  const isSubmit = method !== 'GET'
  const timeoutMs = isSubmit ? TIMEOUT_SUBMIT : TIMEOUT_QUERY

  const headers = { 'Content-Type': 'application/json' }
  if (!skipAuth) {
    const token = getStoredToken()
    if (token) headers.Authorization = 'Bearer ' + token
  } else {
    delete headers.Authorization
  }

  const controller = new AbortController()
  const timer = setTimeout(() => controller.abort(), timeoutMs)

  return new Promise((resolve, reject) => {
    fetch(BASE_URL + options.url, {
      method,
      headers,
      body: options.data !== undefined && method !== 'GET' ? JSON.stringify(options.data) : undefined,
      signal: controller.signal
    })
      .then((res) => res.json().then(
        (json) => ({ statusCode: res.status, data: json }),
        () => ({ statusCode: res.status, data: null })
      ))
      .then((normalized) => {
        clearTimeout(timer)
        handleEnvelope(normalized, resolve, reject, loginRequest)
      })
      .catch((err) => {
        clearTimeout(timer)
        const aborted = err && err.name === 'AbortError'
        reject({ code: -1, message: aborted ? MSG_TIMEOUT : MSG_NETWORK, data: null })
      })
  })
}

// 只给非空值拼查询参数
function withQuery(url, params) {
  const search = new URLSearchParams()
  Object.keys(params || {}).forEach((key) => {
    const value = params[key]
    if (value !== '' && value !== null && value !== undefined) search.append(key, String(value))
  })
  const qs = search.toString()
  return qs ? url + '?' + qs : url
}

// ==================== 登录链路（复用后端现有 /api/auth/* 接口） ====================

/**
 * 发送短信验证码：POST /api/auth/send-code，body {phone}
 * 成功 data 为 null，无倒计时秒数字段；前端自行按 60s 起倒计时。
 * 429 时 data.retryAfterSeconds 用于校正冷却秒数。
 */
export function sendCode(phone) {
  return request({
    url: '/api/auth/send-code',
    method: 'POST',
    data: { phone },
    loginRequest: true
  })
}

/**
 * 手机号 + 验证码登录：POST /api/auth/login，body {phone, code}
 * 商家网页版不传 inviteCode。
 */
export function login(phone, code) {
  return request({
    url: '/api/auth/login',
    method: 'POST',
    data: { phone, code },
    loginRequest: true
  })
}

/**
 * 手机号 + 密码登录：POST /api/auth/login-password，body {phone, password}
 */
export function loginPassword(phone, password) {
  return request({
    url: '/api/auth/login-password',
    method: 'POST',
    data: { phone, password },
    loginRequest: true
  })
}

// ==================== 商家资料 / 工作台接口 ====================

/**
 * 商家资料 + 资质状态：GET /api/merchant/me
 * 出参 {role:'merchant', merchantId, name, contactPhone, contactName, status, profile:{auditStatus,...}}
 */
export function getMerchantMe() {
  return request({
    url: '/api/merchant/me',
    method: 'GET'
  })
}

/**
 * 数据看板：GET /api/merchant/stat?days=
 * days 缺省 7；工作台用 days=1 取今日窗
 */
export function getMerchantStat(query) {
  const src = query && typeof query === 'object' ? query : {}
  const params = {}
  if (src.days) params.days = Number(src.days)
  return request({
    url: withQuery('/api/merchant/stat', params),
    method: 'GET'
  })
}

/**
 * 备货单聚合：GET /api/merchant/pickup-plan?date=&storeId=
 * 工作台徽标用 date=今天（缺省时后端按明天兜底）
 */
export function getMerchantPickupPlan(query) {
  const src = query && typeof query === 'object' ? query : {}
  const params = {}
  if (src.date) params.date = src.date
  if (src.storeId !== '' && src.storeId !== null && src.storeId !== undefined) params.storeId = src.storeId
  return request({
    url: withQuery('/api/merchant/pickup-plan', params),
    method: 'GET'
  })
}

/**
 * 待回复评价计数：GET /api/merchant/reviews/pending-reply-count
 * 出参 data: {count:number}
 */
export function getPendingReplyCount() {
  return request({
    url: '/api/merchant/reviews/pending-reply-count',
    method: 'GET'
  })
}

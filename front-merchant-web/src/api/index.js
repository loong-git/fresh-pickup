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
const TIMEOUT_UPLOAD = 30000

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
    // P12-3 第三批：noBody 显式声明「此端点不收请求体」（如 PUT shortage），此时绝不序列化 '{}'
    const noBody = options.noBody === true
    fetch(BASE_URL + options.url, {
      method,
      headers,
      body: !noBody && options.data !== undefined && method !== 'GET' ? JSON.stringify(options.data) : undefined,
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
 * P12-3 第四批 营销参与态：GET /api/merchant/marketing（无参数，只读）
 * 出参 {seckill:{count,items},freeClaim:{count,items}}；count 是真总数、items 上限 20（非分页）。
 * 本期无报名口，本层不提供任何写通道。
 */
export function getMerchantMarketing() {
  return request({
    url: '/api/merchant/marketing',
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

// ==================== P12-3 第三批：供货明细与缺货登记 ====================

/**
 * 供货明细分页：GET /api/merchant/order-items?date=&status=&page=&size=
 * status 值域 pending_pickup | completed | all；date 空 = 不限自提日期（后端无默认值）；
 * page/size 后端「夹而不拒」并回显生效值。空值不下发。
 */
export function getMerchantOrderItems(query) {
  const src = query && typeof query === 'object' ? query : {}
  const params = {}
  if (src.date) params.date = src.date
  if (src.status) params.status = src.status
  if (src.page) params.page = Number(src.page)
  if (src.size) params.size = Number(src.size)
  return request({ url: withQuery('/api/merchant/order-items', params), method: 'GET' })
}

/**
 * 登记缺货：PUT /api/merchant/order-items/{orderItemId}/shortage，**无请求体**。
 * 端点不收 @RequestBody（fulfill_status 由服务端钉死），故走 noBody 支不序列化请求体；
 * 他商家行与不存在行同为 404「订单不存在」。出参 data 为 null、message 为「已登记缺货」。
 */
export function registerShortage(orderItemId) {
  return request({
    url: '/api/merchant/order-items/' + encodeURIComponent(orderItemId) + '/shortage',
    method: 'PUT',
    noBody: true
  })
}

// ==================== P12-3 第二批：商品 / 字典 / 文件与 429 冷却文案族 ====================
// 全部照手机版（tag pre-merchant-offline = 7421797 的 front-merchant/api/index.js）搬到 fetch 通道，
// 入参/出参/错误形状保持 {code, message, data} reject；页面只 import 这里，不各自造一套。

/**
 * 相对路径 -> 后端可直读 URL：以 '/' 开头的拼 BASE_URL，其余（已是绝对 http(s) URL 等）原样返回；
 * 空值/非字符串回空串。
 */
export function resolveFileUrl(u) {
  if (typeof u !== 'string' || !u) return ''
  return u.charAt(0) === '/' ? BASE_URL + u : u
}

// 入库值前缀（C 端静态根语义）与后端映射前缀（CorsConfig 双映射的另一条）
const UPLOADS_STATIC_PREFIX = '/static/images/uploads/'
const UPLOADS_BACKEND_PREFIX = '/uploads/'
const DISH_STATIC_ROOT_PREFIX = '/static/images/'

/**
 * 商家端商品图预览：/static/images/uploads/<名> 与 /uploads/<名> 归一到 BASE_URL + '/uploads/<名>'；
 * /static/images/<非 uploads>（C 端种子 svg 等后端没有这份）回空串走 emoji 兜底；
 * 其余（绝对 URL 等）走 resolveFileUrl。写库一律用上传出参的 path 键，本函数只管「显示」。
 */
export function merchantFileUrl(u) {
  if (typeof u !== 'string' || !u) return ''
  let name = null
  if (u.indexOf(UPLOADS_STATIC_PREFIX) === 0) name = u.slice(UPLOADS_STATIC_PREFIX.length)
  else if (u.indexOf(UPLOADS_BACKEND_PREFIX) === 0) name = u.slice(UPLOADS_BACKEND_PREFIX.length)
  if (name) return BASE_URL + UPLOADS_BACKEND_PREFIX + name
  if (u.indexOf(DISH_STATIC_ROOT_PREFIX) === 0) return ''
  return resolveFileUrl(u)
}

// 商家生命周期三态文案（真值只在这一处：工作台状态行与商品页写闸门共用）
const MERCHANT_STATUS_TEXT = {
  active: '正常营业',
  suspended: '停业整顿',
  terminated: '已清退'
}

export function merchantStatusText(status) {
  const s = status || ''
  // 未知值/空值原样返回：状态是后端事实，前端不替它猜中文说法
  return MERCHANT_STATUS_TEXT[s] || s
}

/**
 * 429 冷却闸门的秒数取值（页面 import，不复制私有版本）：
 * 优先转述后端 data.retryAfterSeconds（有限正数才 Math.ceil）；拿不到或值不合法回落到调用方给的 fallbackSeconds；
 * fallbackSeconds 也不合法时回硬保守值 60 并 console.warn 留痕（闸门宁可多关一会儿也不能敞开）。
 * 函数名按 P12-3 契约定为 retryAfterOf（新工程不与 f28 的 retrySecondsOf 断言撞名）。
 */
const RETRY_GATE_MIN_SECONDS = 60

export function retryAfterOf(err, fallbackSeconds) {
  const data = (err && err.data) || null
  const n = Number(data && data.retryAfterSeconds)
  if (Number.isFinite(n) && n > 0) return Math.ceil(n)
  const f = Number(fallbackSeconds)
  if (!Number.isFinite(f) || f <= 0) {
    console.warn('[api] retryAfterOf: 调用方漏传该页档位的窗口长度（fallbackSeconds=' + String(fallbackSeconds) + '），已按保守值 ' + RETRY_GATE_MIN_SECONDS + ' 起闸')
    return RETRY_GATE_MIN_SECONDS
  }
  return f
}

/**
 * 429 冷却文案族（唯一生成处，照手机版句式）：
 *   FULL  coolingFullText(label, seconds) → 「<label>请求太频繁，<时长>后可重试」
 *   LEAD  coolingLeadText(label)          → 「<label>请求太频繁，稍后再点重试」
 *   PILL  cooldownPillText(seconds)       → 「<时长>后可重试」
 * <时长> 由 formatCoolingSeconds 单点换算：<=60 紧凑 Ns、>=61 中文「N 分 MM 秒」；非有限正数降级成 LEAD。
 * 只做字符串生成：seconds 由页面把 retryAfterOf 转述的实时剩余秒数喂进来，页内不写死时长。
 */
const COOLING_UNIT = 's'
const COOLING_SUFFIX = '后可重试'

function coolingSkeleton(label) {
  return (label || '') + '请求太频繁，'
}

export function formatCoolingSeconds(seconds) {
  const n = Number(seconds)
  if (!Number.isFinite(n) || n <= 0) return ''
  const c = Math.ceil(n)
  if (c <= 60) return c + COOLING_UNIT
  return Math.floor(c / 60) + ' 分 ' + String(c % 60).padStart(2, '0') + ' 秒'
}

export function coolingLeadText(label) {
  return coolingSkeleton(label) + '稍后再点重试'
}

export function coolingFullText(label, seconds) {
  const n = Number(seconds)
  if (!Number.isFinite(n) || n <= 0) return coolingLeadText(label)
  return coolingSkeleton(label) + formatCoolingSeconds(n) + COOLING_SUFFIX
}

export function cooldownPillText(seconds) {
  const n = Number(seconds)
  if (!Number.isFinite(n) || n <= 0) return ''
  return formatCoolingSeconds(n) + COOLING_SUFFIX
}

// 商品分类字典内置 11 类降级（api 层兜底，只在字典失败/空列表时用，不进缓存）
const DISH_CATEGORY_FALLBACK = [
  { word: '肉蛋水产', definition: 'code:meat', sortOrder: 110 },
  { word: '新鲜蔬菜', definition: 'code:vegetable', sortOrder: 100 },
  { word: '速食', definition: 'code:fastfood', sortOrder: 90 },
  { word: '酒水', definition: 'code:wine', sortOrder: 80 },
  { word: '水果', definition: 'code:fruit', sortOrder: 70 },
  { word: '生鲜', definition: 'code:fresh', sortOrder: 60 },
  { word: '速冻', definition: 'code:frozen', sortOrder: 50 },
  { word: '零食', definition: 'code:snack', sortOrder: 40 },
  { word: '乳饮', definition: 'code:dairy', sortOrder: 30 },
  { word: '粮油', definition: 'code:grain', sortOrder: 20 },
  { word: '百货', definition: 'code:general', sortOrder: 10 }
]

// 模块级缓存只记成功结果（/api/dict 是 IP 10 次/分，来回切页不重复打）；起始为 null，不跨页面生命周期清
let categoryDictCache = null

/**
 * 商品分类字典：GET /api/dict?group=dish_category
 * 出参透传 {code,data,message}；降级时附加 degraded / degradedReason('rate-limited'|'unreachable') /
 * degradedRetryAfterSeconds（429 且后端给读数才带，否则 null）——与手机版同名同义，页面按这些键消费。
 */
export function getDishCategories() {
  if (categoryDictCache) {
    return Promise.resolve({ code: 200, data: categoryDictCache, message: '分类字典命中缓存' })
  }
  return request({ url: withQuery('/api/dict', { group: 'dish_category' }), method: 'GET' }).then(
    (res) => {
      const list = res && Array.isArray(res.data) ? res.data : []
      if (!list.length) return { code: 200, data: DISH_CATEGORY_FALLBACK, degraded: true, degradedReason: 'unreachable' }
      categoryDictCache = list
      return res
    },
    (e) => {
      const reason = (e && Number(e.code) === 429) ? 'rate-limited' : 'unreachable'
      const raw = e && e.data && e.data.retryAfterSeconds
      const retryAfterSeconds = Number.isFinite(Number(raw)) && Number(raw) > 0 ? Number(raw) : null
      return { code: 200, data: DISH_CATEGORY_FALLBACK, degraded: true, degradedReason: reason, degradedRetryAfterSeconds: retryAfterSeconds }
    }
  )
}

// 新增/编辑共用的字段白名单（与 MerchantDishCreateDTO / MerchantDishUpdateDTO 对齐）。
// 编辑白名单刻意不含 stock（后端见 stock 非 null 即 400，改库存走 adjustMerchantDishStock）。
const DISH_UPDATE_FIELDS = ['name', 'price', 'image', 'description', 'category', 'unit', 'emoji', 'bgColor', 'tags', 'limitBuy']
const DISH_CREATE_FIELDS = DISH_UPDATE_FIELDS.concat(['stock'])

// 白名单挑字段：null/undefined 不下发（部分更新语义「本次不动这一列」），空串 '' 照发（主动清空）
function pickDishFields(src, fields) {
  const o = src && typeof src === 'object' ? src : {}
  const data = {}
  fields.forEach((key) => {
    if (o[key] !== undefined && o[key] !== null) data[key] = o[key]
  })
  return data
}

/**
 * 商品列表：GET /api/merchant/dishes?tab=&category=&keyword=（三个筛选都可省，缺省即全部）
 * 一期不分页，data 是数组。
 */
export function getMerchantDishes(query) {
  const src = query && typeof query === 'object' ? query : {}
  const params = {}
  if (src.tab) params.tab = src.tab
  if (src.category) params.category = src.category
  if (src.keyword) params.keyword = src.keyword
  return request({ url: withQuery('/api/merchant/dishes', params), method: 'GET' })
}

/** 商品详情：GET /api/merchant/dishes/{id}（编辑态回填；他商家或不存在同为 404） */
export function getMerchantDish(id) {
  return request({ url: '/api/merchant/dishes/' + encodeURIComponent(id), method: 'GET' })
}

/** 新增商品：POST /api/merchant/dishes（含初始 stock） */
export function createMerchantDish(form) {
  return request({
    url: '/api/merchant/dishes',
    method: 'POST',
    data: pickDishFields(form, DISH_CREATE_FIELDS)
  })
}

/** 编辑商品：PUT /api/merchant/dishes/{id}（部分更新；显式不转发 stock） */
export function updateMerchantDish(id, fields) {
  return request({
    url: '/api/merchant/dishes/' + encodeURIComponent(id),
    method: 'PUT',
    data: pickDishFields(fields, DISH_UPDATE_FIELDS)
  })
}

/**
 * 库存增量调整：PUT /api/merchant/dishes/{id}/stock，body {delta}（|delta| ≤ 1000）
 * 出参 data 是落库后的真实库存——页面以本返回值回显，不自己加。
 */
export function adjustMerchantDishStock(id, delta) {
  return request({
    url: '/api/merchant/dishes/' + encodeURIComponent(id) + '/stock',
    method: 'PUT',
    data: { delta: Number(delta) }
  })
}

/** 上下架：PUT /api/merchant/dishes/{id}/on-sale，body {onSale: 1|0}（TINYINT 口径用数字不用布尔） */
export function setMerchantDishOnSale(id, onSale) {
  return request({
    url: '/api/merchant/dishes/' + encodeURIComponent(id) + '/on-sale',
    method: 'PUT',
    data: { onSale: Number(onSale) }
  })
}

/**
 * 商家图片上传：POST /api/merchant/uploads（multipart，字段名固定 file）
 * 用 fetch + FormData（不手拼 Content-Type，边界由浏览器生成），30s 超时；出参 {path, url}，入库取 path。
 * 信封/401/403 语义与 request 通道一致（走同一个 handleEnvelope）。
 */
export function uploadMerchantImage(file) {
  const controller = new AbortController()
  const timer = setTimeout(() => controller.abort(), TIMEOUT_UPLOAD)
  const headers = {}
  const token = getStoredToken()
  if (token) headers.Authorization = 'Bearer ' + token
  const formData = new FormData()
  formData.append('file', file)
  return new Promise((resolve, reject) => {
    fetch(BASE_URL + '/api/merchant/uploads', {
      method: 'POST',
      headers,
      body: formData,
      signal: controller.signal
    })
      .then((res) => res.json().then(
        (json) => ({ statusCode: res.status, data: json }),
        () => ({ statusCode: res.status, data: null })
      ))
      .then((normalized) => {
        clearTimeout(timer)
        handleEnvelope(normalized, resolve, reject, false)
      })
      .catch((err) => {
        clearTimeout(timer)
        const aborted = err && err.name === 'AbortError'
        reject({ code: -1, message: aborted ? MSG_TIMEOUT : MSG_NETWORK, data: null })
      })
  })
}

// ==================== P12-3 第五批：结算账单（只读）与评价管理（回复） ====================

/**
 * 结算单分页列表：GET /api/merchant/settlements?pageNum=&pageSize=
 * 出参 data: {depositAccount, list, total, pageNum, pageSize}；后端越界 400 不夹取。
 */
export function getMerchantSettlements(query) {
  const src = query && typeof query === 'object' ? query : {}
  const params = {}
  if (src.pageNum !== undefined && src.pageNum !== null && src.pageNum !== '') params.pageNum = Number(src.pageNum)
  if (src.pageSize !== undefined && src.pageSize !== null && src.pageSize !== '') params.pageSize = Number(src.pageSize)
  return request({ url: withQuery('/api/merchant/settlements', params), method: 'GET' })
}

/**
 * 结算单挂锚明细：GET /api/merchant/settlements/{id}/items
 * 出参 data 为数组；他商家或不存在的账单同为 404「账单不存在」。
 */
export function getMerchantSettlementItems(id) {
  return request({
    url: '/api/merchant/settlements/' + encodeURIComponent(id) + '/items',
    method: 'GET'
  })
}

/**
 * 商家评价分页列表：GET /api/merchant/reviews?page=&size=
 * 出参 data: {list, page, size, total, hasMore}；page/size 越界 400 不夹取。
 */
export function getMerchantReviews(query) {
  const src = query && typeof query === 'object' ? query : {}
  const params = {}
  if (src.page !== undefined && src.page !== null && src.page !== '') params.page = Number(src.page)
  if (src.size !== undefined && src.size !== null && src.size !== '') params.size = Number(src.size)
  return request({ url: withQuery('/api/merchant/reviews', params), method: 'GET' })
}

/**
 * 商家回复评价：POST /api/merchant/reviews/{id}/reply，body {content}（1~500 字）
 * 一评一回，重复回复覆盖上一条；校验与软词闸门均在服务端，本层只转发 content 原值。
 */
export function replyMerchantReview(id, content) {
  return request({
    url: '/api/merchant/reviews/' + encodeURIComponent(id) + '/reply',
    method: 'POST',
    data: { content }
  })
}

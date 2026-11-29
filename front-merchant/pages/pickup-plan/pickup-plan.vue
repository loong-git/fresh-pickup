<template>
  <view class="page-container">
    <!-- ==================== 1. 日期条 ====================
             显示值只取后端回显的 effectiveDate：date 不传时后端按「明天」兜底并回显生效日期，
             页面若自己 new Date() 算一个来显示，就等于把同一条口径在两端各存一份，迟早漂移（静默改口径） -->
    <view class="card date-card">
      <!-- 字段名标签：只有一个裸日期摆在这里会被读成「今天 11 号的单不见了」，
           措辞与 plan-orders 的 .picker-label 逐字一致（同一枚日期在两端不能两种叫法） -->
      <view class="date-field-row">
        <text class="date-field-label">自提日期</text>
        <!-- 首屏 date 不传、由后端按「明天」兜底并回显：屏上只摆一枚日期会被读成「今天」，
             故在字段名旁标注口径（只标注，默认值与请求参数都不动） -->
        <text class="date-default-hint">默认明天</text>
      </view>
      <view class="date-row">
        <view class="date-step" hover-class="pill-hover" @click="stepDay(-1)">前一天</view>
        <text class="date-current">{{ effectiveDate || '--' }}</text>
        <view class="date-step" hover-class="pill-hover" @click="stepDay(1)">后一天</view>
      </view>
      <view class="date-sub-row">
        <!-- 「看明细」是两页唯一贯通入口：裸 text 的命中区只有字形那一小块（约 60×25px）且无按下态，
             点在字外就没反应，相邻的「前一天/后一天」反倒更像按钮；这里统一收成胶囊 + hover-class -->
        <view class="date-quick" hover-class="pill-hover" @click="goToday">今天</view>
        <!-- P11-8 片②（D4）波次直选：uni-app 内建 date picker 包住文字链（plan-orders 的 date-picker
             同款组件用法），选定后与 stepDay/goToday 同款清态路径（冷却闸 → 清 probe 态 → 整页重拉）；
             步进/今天/空态顺延入口零触碰，仍只由用户点击触发 -->
        <picker class="date-pick-picker" mode="date" :value="queryDate || effectiveDate" @change="onPickDate">
          <view class="plan-entry" hover-class="pill-hover">
            <text>选日期 ›</text>
          </view>
        </picker>
        <view class="plan-entry" hover-class="pill-hover" @click="goOrders">看明细 ›</view>
      </view>
    </view>

    <!-- ==================== 2. 加载中（首屏与切日期后的重拉都走这一态，避免旧日期的单子被读成新日期的） ==================== -->
    <view v-if="viewState === 'loading'" class="card loading-card">
      <text class="loading-text">正在加载备货单…</text>
    </view>

    <!-- ==================== 3. 错误态（≠ 空态：空态是服务端确认「该日一单都没有」，错误态是根本没拿到数据） ====================
             两层式照 dishes.vue：主文案是人话，后端 message 原文降为第二行小字（api 层 handleEnvelope 保证 reject 带 message） -->
    <view v-else-if="viewState === 'error'" class="card">
      <view class="error-row">
        <text class="error-lead">{{ errorLeadText }}</text>
        <text v-if="errorText" class="guide-tip">{{ errorText }}</text>
        <text v-if="errorRetryable && !retryLock" class="error-retry" @click="loadPlan(true)">点击重试</text>
        <text v-else-if="errorRetryable" class="error-retry error-retry-cooling">{{ retryPillText }}</text>
        <text v-if="!errorRetryable" class="guide-link" @click="goWorkspace">回工作台</text>
      </view>
    </view>

    <!-- ==================== 4. 空态（服务端 200 且 groups 为空） ==================== -->
    <view v-else-if="viewState === 'empty'" class="card empty-card">
      <view class="empty-row">
        <text class="empty-text">该日无待备货</text>
      </view>
      <!-- P11-4 片②（D7/D8/D9）空态顺延探测：
           probe 到后两天有单 → 出入口行「{date} 波次有 N 单 › 点击查看」（点击才切，绝不自动跳日期）；
           probe 探明两日全空 → 补一句诚实文案（区分「顺延单在后天以外」与「真无单」）；
           probe 在途或失败 → 两行都不渲染，空态维持原样 -->
      <view v-if="probeResult" class="empty-probe-row" hover-class="pill-hover" @click="goProbeWaves">
        <text class="empty-probe-entry">{{ probeResult.date }} 波次有 {{ probeResult.orderCount }} 单 › 点击查看</text>
      </view>
      <text v-else-if="probeNoWaves" class="empty-probe-none">近两日波次暂无待备货订单</text>
      <!-- 两个方向的出口都给：只留「看后一天」等于假定商家想往后翻，
           而周末/节假日前一天恰恰要往前找备货量 -->
      <view class="empty-actions">
        <text class="guide-link" @click="stepDay(-1)">看前一天</text>
        <text class="guide-link" @click="stepDay(1)">看后一天</text>
      </view>
    </view>

    <!-- ==================== 5. 就绪：按自提点分组聚合 ==================== -->
    <template v-else>
      <!-- P11-22（D1）合计行：纯 computed 汇总（非交互、不给按下态），口径单源见 planTotals：
           storeCount=组数、orderCount=Σ 各组 orderCount（与每组「N 单」同一读数同源）；
           items[].quantity 是菜品件数口径，与「N 单」不同源，故不加「总件数」维度、不发明新口径。
           groups 为空/未就绪时 planTotals 为 null，整行不渲染 -->
      <view v-if="planTotals" class="card totals-card">
        <text class="totals-text">共 {{ planTotals.storeCount }} 店 · {{ planTotals.orderCount }} 单</text>
      </view>
      <view
        class="card group-card"
        v-for="(g, gi) in groups"
        :key="(g.storeId === null || g.storeId === undefined ? 'n' : 's') + g.storeId + '-' + gi"
      >
        <view class="group-head">
          <text class="group-store">{{ storeNameOf(g) }}</text>
          <text class="group-count">{{ countOf(g.orderCount) }} 单</text>
        </view>
        <view class="plan-line" v-for="(it, ii) in itemsOf(g)" :key="(it.dishId == null ? 'x' : it.dishId) + '-' + ii">
          <text class="plan-name">{{ it.dishName || '未命名商品' }}</text>
          <text class="plan-qty">× {{ countOf(it.quantity) }}</text>
        </view>
        <view v-if="!itemsOf(g).length" class="plan-line">
          <text class="plan-empty-line">该自提点暂无条目</text>
        </view>
      </view>

      <!-- 导出文本：复制 + 只读文本视图两条路并存。
           非 secure context / 浏览器拒绝剪贴板权限时 setClipboardData 会走 fail/reject，
           这一路必须如实说「复制失败」并把文本展开让商家长按手抄，绝不能照旧 toast「已复制」（静默假成功） -->
      <view class="card export-card">
        <!-- P11-22（D3/D4）合并导出钮与单日导出钮并排：在飞（mergingExport）时两钮同置灰——
             复用 common.css 的 .btn-main.btn-disabled 禁用族 + :disabled 真闸。
             「与单日导出互斥」落在模板层（两条路共用 copyHint 常驻行与剪贴板，并发会互相覆盖结果），
             单日导出的点击逻辑 copyPlanText 一字未动 -->
        <!-- P11-25（D3）：合并钮禁用态并入 _copying（单日导出在飞也置灰合并钮，与 copyPlanText 入口
             _copying||mergingExport 早退构成双向互斥）；_copying 是实例属性（照 _loadingXXX 族不进 data），
             该置灰是兜底视觉闸，硬互斥在 copyPlanText 的入口早退那一行 -->
        <view class="export-actions">
          <button class="btn-main" :class="{ 'btn-disabled': mergingExport }" :disabled="mergingExport" @click="copyPlanText"><text>导出文本</text></button>
          <button class="btn-main export-btn-merge" :class="{ 'btn-disabled': mergingExport || _copying }" :disabled="mergingExport || _copying" @click="mergeExportTodayTomorrow"><text>{{ mergingExport ? '合并中…' : '合并导出（今天+明天）' }}</text></button>
        </view>
        <view class="export-toggle" @click="toggleExportText">
          <text class="export-toggle-text">{{ showExportText ? '收起文本' : '展开文本' }}</text>
        </view>
        <text v-if="copyHint" class="copy-hint" :class="{ 'copy-hint-ok': copyOk }">{{ copyHint }}</text>
        <textarea
          v-if="showExportText"
          class="export-textarea"
          :value="planText"
          readonly
        />
      </view>
    </template>

    <view class="page-bottom-space"></view>
  </view>
</template>

<script>
// 商家端备货单（G-03 / F-17 只读页）：GET /api/merchant/pickup-plan 按自提点聚合待备货量。
// 三条页面纪律：① 生效日期一律用后端回显值渲染（页内不自行推算显示值）；
// ② 归属由服务端解析，本页不发任何 merchantId；③ 四态单值互斥，不用多个布尔标志叠加（照 dishes.vue 的 viewState）。
// 401 由 api 层统一清态回登录页，本页不再处理跳转；403/404 是确定性失败，给「回工作台」而非重试。
import { getMerchantPickupPlan, retrySecondsOf, coolingFullText, coolingLeadText, cooldownPillText } from '@/api/index.js'
import '@/styles/common.css'

// 429 冷却秒数的回落档：本端点（GET /api/merchant/pickup-plan）限流窗口是 60 秒
// （MerchantOrderController:53 USER 30 次 / 60 秒），故回落取 60。
// 起锁值优先转述后端 429 data 里的 retryAfterSeconds（F-22 下发、F-23 起请求层 reject 带 data），
// 取不到才回落到本常量。回落值取整个窗口，因为它是「后端不给数时唯一确定的保守上限」；
// 回速（30 次/分实测只有 2 秒）是桶回充一格的间隔，不代表重试一定不挨 429 —— 两个数不是一回事，别混用。
const RETRY_COOLING_SECONDS = 60

// 本页路由（滚轮栈顶守卫用，须与 pages.json 的 path 逐字一致）
const PAGE_ROUTE = 'pages/pickup-plan/pickup-plan'

export default {
  data() {
    return {
      // 请求要下发的日期（'' = 不带 date，由后端默认「明天」兜底）：只进请求，不参与显示
      queryDate: '',
      // 后端回显的生效日期（YYYY-MM-DD）：日期条唯一显示源
      effectiveDate: '',
      groups: [],
      // 四态互斥：loading | error | empty | ready
      viewState: 'loading',
      errorText: '',
      errorCode: 0,
      // 只读文本视图是否展开（折叠是默认，复制失败时代码自动展开）
      showExportText: false,
      // 复制结果的常驻提示（成功/失败都落这一行：toast 一闪而过，长按手抄这句得留在屏上）
      copyHint: '',
      // copyHint 是当前这条复制「成功」时写的（仅驱动颜色：成功不该穿失败那身红）
      copyOk: false,
      // P11-22（D4）合并导出在飞态：驱动合并钮「合并中…」置灰与单日导出互斥禁用（进 data 因模板要读它）。
      // 防重双闸：按钮 :disabled 是第一道，mergeExportTodayTomorrow 的单飞早退兜连点竞态
      mergingExport: false,
      // 429 冷却剩余秒数（>0 时重试按钮不可点）与驱动它的定时器：与 dishes.vue 同口径，
      // 限流态下的「重试」必须有秒级闸门，否则每次点都在给这个桶续命
      // FE-5：这枚读数降级为「每秒由锚点现算出来的派生值」，判据名一个不改
      // （模板的重试冷却行/retryPillText、retryCoolingBlocked 与 onShow 的闸门判定仍读 retryLock）。
      // 改前是 setInterval 里 -- 自减：H5 后台标签页会把 interval 压到远慢于 1 秒，回到前台时屏上的数
      // 比真实剩余少。闸门真值改存下面那枚墙上时钟到期锚点（ms），形状照 FE-5 契约点名的
      // front-partner/pages/verify/verify.vue（retryLockUntil + retryLockRemaining），不另起闸门抽象；
      // 锚点仍只由 api 层 retrySecondsOf 转述的后端秒数换算，页内零推算时长。
      // stop*/onUnload 成对归零：残值会让下一实例读到上一实例的数字。
      retryLock: 0,
      retryLockTimer: null,
      // 429 冷却的墙上时钟锚点（ms）：本页这把闸门的真值出处（FE-5）
      retryLockUntil: 0,
      // P11-4 片②（D7-D9）空态顺延探测展示态（计数锚 _probeSeq 不进 data，与 _loadingPlan 同为非响应式实例属性）：
      // probeResult 非 null → 空态卡出「{date} 波次有 N 单 › 点击查看」入口行（点击才切日期，D8 不自动跳）；
      // probeNoWaves 仅当 probe 探明近两日全空才 true → 空态补「近两日波次暂无待备货订单」（D9 诚实口径）；
      // probe 在途或失败时两者保持空 → 空态维持原样（probe 是增益不是必须，失败静默不追加错误态）
      probeResult: null,
      probeNoWaves: false
    }
  },
  computed: {
    // P11-22（D1/D2）合计口径（单源）：storeCount=组数（每组一个自提点）、orderCount=Σ groups.orderCount。
    // Σ 的归集照本页 probe 的 wavesOf 同款 reduce + countOf 兜非数值，与 P11-21 工作台备货徽标同族口径。
    // 刻意不加「总件数」维度：items[].quantity 是菜品件数（同一商品跨单聚合后的量），与「N 单」是两个口径，
    // 合计只转述既有读数、不发明新口径。groups 为空/未就绪 → null：模板整行不渲染、planText 不追加合计行
    planTotals() {
      return this.totalsOfGroups(this.groups)
    },
    // 纯文本导出内容：`生效日期 · 店名` 换行后每行两条空格 + `商品名 × 数量`，
    // 末尾（有数据时）追加合计行「合计：X 店 Y 单」（P11-22 D2，与页面合计行同一 planTotals 口径）。
    // 生成逻辑抽成 buildPlanText(date, groups)（P11-22 D3）：单日导出与合并导出共用同一份，
    // 既有格式逐字保留、只在末尾追加合计行
    planText() {
      const body = this.buildPlanText(this.effectiveDate, this.groups)
      if (!body) return ''
      const t = this.planTotals
      return t ? body + '\n合计：' + t.storeCount + ' 店 ' + t.orderCount + ' 单' : body
    },
    // F-23-fix/FF-1：429 这行不带时长，秒数只在闸门那一处（本页模板的 retryLock 倒计时行）出现一次
    // X-2（四路分流，母版 dashboard.vue 的 errorLeadText）：改前的最后一行是无条件兜底，500/400 都被说成
    // 「请检查网络后重试」，与同屏第二行透出的后端 500 原文（R.java「服务开小差了，请稍后重试」）
    // 因果方向相反；判据：只有网络层失败才说检查网络，500 说服务端处理出错，其余不猜成因
    // F-28.5 路 B：429 一支并入 api 层冷却文案族（coolingLeadText），点名「备货单」这把锁
    errorLeadText() {
      if (this.errorCode === 429) return coolingLeadText('备货单')
      if (this.errorCode === 403) return '暂无权限查看备货单，请回工作台确认账号状态'
      // 列表端点的 404 只有「后端还没更新/路径不通」这一种解释（本页不按 id 取单行），
      // 服务起来后重试就能成，故不照 dishes.vue 那样把 404 归入「重试无望」
      if (this.errorCode === 404) return '备货单接口暂不可用，可能是后端服务还没更新，请稍后重试'
      // 500：服务端处理出错，与「网络不通」是方向相反的两种因果，不能再共用一句「请检查网络」
      if (this.errorCode === 500) return '备货单加载失败，服务端处理出错，稍后重试'
      // 只有网络层失败（api 层 request 的 fail 支回 code:-1 / message「网络异常」，见 front-merchant/api/index.js 其中网络支的 reject({ code: -1, message: '网络异常' })）
      // 才说「请检查网络后重试」
      if (this.errorCode <= 0) return '备货单加载失败，请检查网络后重试'
      // 其余服务端业务码（400 一类）：不猜成因，报「加载失败」＋第二行透出后端 message 原文
      return '备货单加载失败，请稍后重试'
    },
    // 重试有没有可能成功：只有 403（角色闸门，重试必然还是同一枚错误）判死并给「回工作台」出口；
    // 401 走不到这一态（请求层已回登录页），404/429/网络异常都属于「等一下或修好就能成」
    errorRetryable() {
      return this.errorCode !== 403
    },
    // 冷却中的时长短式：句式生成在 api 层 cooldownPillText，归因由同卡 errorLeadText 那一行给出（X-5）
    retryPillText() {
      return cooldownPillText(this.retryLock)
    }
  },
  onShow() {
    // FE-5：回前台先按墙上时钟锚点重算一次派生读数，再让下面那道闸门判它（verify.vue onShow 首行口径）。
    // 隐藏标签页里 setInterval 被节流（可低到 1 次/分），锚点一直是准的，但屏上的数会停在最后一次
    // tick 算出的旧值——不重算就把「已经到期的锁」继续显示成「还在冷却」，也就会把本可以发的
    // onShow 请求无谓地挡掉。
    this.retryLock = this.retryLockRemaining()
    // X-4：429 冷却期内这一路静默跳过（判据逐字照 marketing.vue / dashboard.vue 与本页同批的
    // plan-orders.vue onShow；回页不是用户的点击，弹「太频繁」反而莫名，且错误卡在手时倒计时行本来就在屏上）。
    // 改前这一路是全页唯一没被闸门覆盖的自动重拉口：日期步进与错误卡重试都拦了，唯独每次回到本页
    // 都会无条件 loadPlan，限流窗口内反复进出就是在给这个桶续命、并把倒计时覆写回满值。
    if (this.retryLock > 0) return
    // 每次进入重拉（明细页/别的页返回时也保证看到的是当前真实待备货量），带 in-flight 守卫防连点
    this.loadPlan()
  },
  // #ifdef H5
  onReady() {
    // 页面级滚轮兜底：index.html 锁 html,body overflow:hidden 后 PC 滚轮默认滚动失效，手动接管页面滚动
    this._pageWheelHandler = (e) => this.onPageWheel(e)
    document.addEventListener('wheel', this._pageWheelHandler, { passive: false })
  },
  // #endif
  onUnload() {
    // #ifdef H5
    if (this._pageWheelHandler) {
      document.removeEventListener('wheel', this._pageWheelHandler)
      this._pageWheelHandler = null
    }
    // #endif
    // 冷却计时器随页销毁一起清：setInterval 挂在 window 上，不摘就会在页面卸载后
    // 继续每秒写一次已死组件的状态
    this.stopRetryLock()
  },
  methods: {
    // ==================== 数据加载 ====================
    // @param {boolean} [resetView] 日期变了要立刻退回加载态，让旧日期的组让位（否则会被读成新日期的结果）；
    //                              onShow 的静默重拉不传，已有组卡片时保持可见，避免每次回页闪一次白卡
    async loadPlan(resetView) {
      // 并发守卫：onShow 重拉 + 日期步进连点 + 错误卡重试可叠加，慢失败不能盖掉快成功
      if (this._loadingPlan) {
        // 在途期间日期又步进了一格：不能吞掉（否则日期条已变、卡片还是上一天的），排队等收尾后按最新条件重拉
        this._reloadQueued = true
        return
      }
      this._loadingPlan = true
      const reqDate = this.queryDate
      if (resetView || this.viewState !== 'ready') this.viewState = 'loading'
      try {
        const res = await getMerchantPickupPlan({ date: reqDate })
        const data = (res && res.data) || {}
        // 回包晚于步进（在途期间用户又点了一格）：整批丢弃，按最新日期重发，
        // 绝不用上一天的组渲染当前日期——那是「日期写着 12 号、内容是 11 号」的两套真值
        if (this.queryDate !== reqDate) {
          this._reloadQueued = true
          return
        }
        // 生效日期取后端回显；后端没回显时才退回本次请求值，仍是「一份真值」而非页内推算
        this.effectiveDate = String(data.date || reqDate || '')
        const groups = Array.isArray(data.groups) ? data.groups : []
        this.groups = groups
        this.errorText = ''
        this.errorCode = 0
        this.copyHint = ''
        this.copyOk = false
        // 空态判定：一条组都没有（有组但组内空条目仍算 ready，卡片自会显示「暂无条目」）
        this.viewState = groups.length ? 'ready' : 'empty'
        // P11-4 片②（D7）：probe 展示态每轮成功回包作废重建（残留值绝不跨轮复用），_probeSeq 同步自增 ——
        // 在途 probe 回包靠它识别「自己已过期」（见 probeNextWaves）；真空态再自动顺延探测后两天
        this._probeSeq = (this._probeSeq || 0) + 1
        this.clearProbeState()
        if (!groups.length) this.probeNextWaves(this._probeSeq, reqDate)
      } catch (e) {
        if (e && e.code === 401) {
          // 跳转与清态都由请求层做完（含「请先登录」toast），这里只停在加载态，不闪现错误卡
          this.viewState = 'loading'
          return
        }
        if (this.queryDate !== reqDate) {
          this._reloadQueued = true
          return
        }
        this.errorText = (e && e.message) || ''
        this.errorCode = Number((e && e.code) || 0)
        // 429：给秒级冷却闸门，冷却期内按钮点不动 —— 否则用户每点一次都在续这个限流桶，
        // 来回几次就把后面 1 分钟的全部分额度花光（照 dishes.vue 的 loadDishes 错误分支）
        if (Number(e && e.code) === 429) this.startRetryLock(e)
        else this.stopRetryLock()
        this.viewState = 'error'
      } finally {
        this._loadingPlan = false
        if (this._reloadQueued) {
          this._reloadQueued = false
          this.loadPlan(true)
        }
      }
    },
    // ==================== 空态顺延探测（P11-4 片②，契约 D7-D10：docs/十一期规划/P11-4-三新方向契约.md） ====================
    // 触发链：loadPlan 成功且 groups=[]（真空态）→ probeNextWaves → 空态卡入口行 → 点击 goProbeWaves 切日期重拉。
    // probe 是 loadPlan 的后续增益动作，刻意不走 loadPlan：不重入 _loadingPlan/_reloadQueued 守卫
    // （probe 在途时步进/onShow 重拉照常并发互不影响），也不切 loading —— 探测期间页面维持既有空态原样。
    // D8 红线：绝不自动跳日期 —— probe 只探不切，入口点击才动 queryDate（用户选的日期主权不动）。
    async probeNextWaves(seq, reqDate) {
      // 基准与 stepDay 同构（本次请求值 → 回显 → 本地今天）：reqDate 是本轮请求值快照；
      // 首屏 date 不传（后端按「明天」兜底）时取刚回显的生效日期。基准只用来算两个探测日，屏上日期仍只认回显
      const base = reqDate || this.effectiveDate || this.todayStr()
      const d = this.parseDate(base) || this.newToday()
      const day1 = new Date(d); day1.setDate(day1.getDate() + 1)
      const day2 = new Date(d); day2.setDate(day2.getDate() + 2)
      const date1 = this.fmtDate(day1)
      const date2 = this.fmtDate(day2)
      try {
        // D7：最多探 2 天、每天一发单请求，Promise.all 并发；任一失败整体进 catch → 静默（不追加错误态）
        const results = await Promise.all([
          getMerchantPickupPlan({ date: date1 }),
          getMerchantPickupPlan({ date: date2 })
        ])
        // 慢回包竞态闸：落值前必须仍命中发起时的那一轮空态（seq 相同且未离开 empty）——
        // 中途任何一次成功回包（步进/重试/onShow 重拉）都 ++ 过 _probeSeq，旧 probe 整批丢弃，
        // 绝不用旧日期的探测结果渲染新一轮空态
        if (seq !== this._probeSeq || this.viewState !== 'empty') return
        // 单数与 ready 态卡片同源：组出参 orderCount（api 层 JSDoc 确认必有），countOf 兜非数值
        const wavesOf = (res) => {
          const groups = (res && res.data && Array.isArray(res.data.groups)) ? res.data.groups : []
          return groups.reduce((sum, g) => sum + this.countOf(g && g.orderCount), 0)
        }
        const n1 = wavesOf(results[0])
        const n2 = wavesOf(results[1])
        // D7 最小实现：只出第一个有单的日期入口（两天都有时也只给最近那天，商家顺延翻看自然覆盖另一天）
        if (n1 > 0) this.probeResult = { date: date1, orderCount: n1 }
        else if (n2 > 0) this.probeResult = { date: date2, orderCount: n2 }
        else this.probeNoWaves = true   // D9：近两日探明全空 → 空态补一句诚实文案（真无单，不是顺延在更远）
      } catch (e) {
        // 静默：probe 是增益不是必须，失败时空态文案维持原样
      }
    },
    // 入口点击（D8）：唯一由 probe 引导的动日期处 —— 照 goToday 同形，先过 429 步进闸门（X-4：闸门覆盖全部出口）再切重拉
    goProbeWaves() {
      if (this.retryCoolingBlocked()) return
      const target = this.probeResult && this.probeResult.date
      if (!target) return
      this.queryDate = target
      this.clearProbeState()
      this.loadPlan(true)
    },
    // 清空 probe 展示态：日期被改（stepDay/goToday/goProbeWaves）与每轮成功回包重建前都调；
    // probeResult/probeNoWaves 成对清（空态两行互斥渲染靠它们），残留值绝不跨轮复用
    clearProbeState() {
      this.probeResult = null
      this.probeNoWaves = false
    },
    // ==================== 日期步进 ====================
    // X-4：闸门要覆盖全部出口（改前只拦住错误卡的「点击重试」，日期步进与 onShow 全旁路）。
    // 纪律三条：①不新增第二个闸门状态，读的就是既有 retryLock（数值只来自后端 data.retryAfterSeconds，
    // 经 startRetryLock→retrySecondsOf）；②调用点放在 queryDate 被改动之前，拦下时页面上那枚日期不动；
    // ③不静默，给带秒数的反馈。返回 true = 本次已拦下，调用方直接 return。
    retryCoolingBlocked() {
      if (this.retryLock <= 0) return false
      uni.showToast({ title: coolingFullText('备货单', this.retryLock), icon: 'none' })
      return true
    },
    // 步进基准优先取本次请求带出去的 queryDate（它是「页面上那枚日期想要的值」，改一步即生效），
    // 回显值 effectiveDate 只在成功时更新：慢网下连点时它还是上一轮的日期，
    // 以它为基准会把第 2、3 次点击算成同一天的 +1，三次点击只前进一格（点被吞掉）；
    // 两者都没有（首屏就失败、queryDate 仍为空）才退到本地今天——这个值只进请求，
    // 屏幕上的日期仍然只认回显
    stepDay(delta) {
      if (this.retryCoolingBlocked()) return
      const base = this.queryDate || this.effectiveDate || this.todayStr()
      const d = this.parseDate(base) || this.newToday()
      d.setDate(d.getDate() + delta)
      this.queryDate = this.fmtDate(d)
      // P11-4 片②：日期主权在用户，一改就作废旧探测入口/文案（在途 probe 回包由 seq 锚整批丢弃）
      this.clearProbeState()
      this.loadPlan(true)
    },
    goToday() {
      if (this.retryCoolingBlocked()) return
      this.queryDate = this.todayStr()
      this.clearProbeState()
      this.loadPlan(true)
    },
    // ==================== 直选日期（P11-8 片② D4） ====================
    // uni-app 内建 date picker（plan-orders 同款组件用法）的 @change 落点：与 stepDay/goToday 同款
    // 清态路径——先过 429 冷却闸（X-4：闸门覆盖全部动日期出口，拦截时屏上那枚日期不动），
    // 再 queryDate=选定值 + 清 probe 展示态（在途 probe 回包由 seq 锚整批丢弃）+ 整页重拉（loading 接管）。
    // 选定值按本页 parseDate 的同一把尺子验形状（picker 恒回 YYYY-MM-DD，空值/畸值直接不动）；
    // 取消选择不触发 change，页内日期自然不动——后一天/前一天/今天/顺延入口零触碰
    onPickDate(e) {
      if (this.retryCoolingBlocked()) return
      const v = String((e && e.detail && e.detail.value) || '')
      if (!this.parseDate(v)) return
      this.queryDate = v
      // 日期主权在用户，一改就作废旧探测入口/文案（stepDay 同款）
      this.clearProbeState()
      this.loadPlan(true)
    },
    todayStr() {
      return this.fmtDate(this.newToday())
    },
    newToday() {
      const n = new Date()
      return new Date(n.getFullYear(), n.getMonth(), n.getDate())
    },
    parseDate(s) {
      const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(String(s || ''))
      if (!m) return null
      const d = new Date(Number(m[1]), Number(m[2]) - 1, Number(m[3]))
      return Number.isNaN(d.getTime()) ? null : d
    },
    fmtDate(d) {
      return d.getFullYear() + '-' + this.pad2(d.getMonth() + 1) + '-' + this.pad2(d.getDate())
    },
    pad2(n) {
      return (n < 10 ? '0' : '') + n
    },
    // ==================== 导出文本（P11-22：单日 + 多日合并，docs/十一期规划/P11-22-备货单合计与合并导出契约.md） ====================
    // 合计归集（planTotals computed 与合并导出每段合计共用的单一口径出处）：Σ 归集照 probe 的 wavesOf
    // 同款 reduce + countOf 兜非数值；空组 → null（模板不渲染、文本不追加）
    totalsOfGroups(groups) {
      const list = Array.isArray(groups) ? groups : []
      if (!list.length) return null
      return {
        storeCount: list.length,
        orderCount: list.reduce((sum, g) => sum + this.countOf(g && g.orderCount), 0)
      }
    },
    // 单日导出文本生成（planText computed 与合并导出每段共用，P11-22 D3）：date 缺省时店名头不带日期前缀，
    // 其余格式与改前 planText 逐字一致（`生效日期 · 店名` + 两空格缩进的 `商品名 × 数量`）
    buildPlanText(date, groups) {
      const list = Array.isArray(groups) ? groups : []
      return list
        .map((g) => {
          const head = date ? date + ' · ' + this.storeNameOf(g) : this.storeNameOf(g)
          const lines = this.itemsOf(g).map((it) => '  ' + (it.dishName || '未命名商品') + ' × ' + this.countOf(it.quantity))
          return lines.length ? [head].concat(lines).join('\n') : head
        })
        .join('\n')
    },
    // showToast: false —— uni-h5 的 setClipboardData 默认会自己弹一枚「复制成功」，
    // 那等于在页面还没知道真实结果前先替页面宣布成功；关掉它，文案由本页按 success/fail 分支决定
    async copyPlanText() {
      // P11-25（D3）：单日导出在飞闸——与合并导出双向互斥（合并在飞已禁单日钮，这里补反向），
      // 两路并发写剪贴板后完成者覆盖，商家会以为复制了单日实际是两日文本
      if (this._copying || this.mergingExport) return
      this._copying = true
      try {
        const text = this.planText
        if (!text) {
          uni.showToast({ title: '当前没有可导出的备货内容', icon: 'none' })
          return
        }
        try {
          await uni.setClipboardData({ data: text, showToast: false })
          // 成功也要落到常驻行位（不只 toast）：非可信上下文下 setClipboardData 可能既不 reject
          // 又没真写进去，只剩一次性 toast 就是「静默假成功」，商家得能在屏上回头核对这句
          this.copyHint = '已复制到剪贴板，可粘贴核对'
          this.copyOk = true
          uni.showToast({ title: '已复制', icon: 'none' })
        } catch (e) {
          // 失败就说失败并把只读文本展开（非 secure context 下剪贴板会走到这一路）
          this.copyHint = '复制失败，请长按文本框手动复制'
          this.copyOk = false
          this.showExportText = true
          uni.showToast({ title: this.copyHint, icon: 'none', duration: 2000 })
        }
      } finally {
        this._copying = false
      }
    },
    toggleExportText() {
      this.showExportText = !this.showExportText
      if (this.showExportText) {
        this.copyHint = ''
        this.copyOk = false
      }
    },
    // ==================== 多日合并导出（P11-22 D3-D5） ====================
    // 「合并导出（今天+明天）」：Promise.all 并发 2 发 getMerchantPickupPlan（date=本地今天/本地明天；
    // 并发姿势照本页 probeNextWaves，30 次/分桶 2 发安全），按日期分段拼接（每段【YYYY-MM-DD】日期头 +
    // 该日与单日导出同构的店明细 + 该日合计行）后走与 copyPlanText 同一条复制路径。
    // 日期口径：本页既有 todayStr()/newToday()/fmtDate() 即 workspace.vue P11-21 localToday 同族
    // （new Date() 取本地时区年月日拼 YYYY-MM-DD；两端均无共享 utils/time.js，故本地复用不另造；
    // 与服务端 CURDATE() 可能存在时区差异——H5 端本地即北京时间）。上限钉死 2 天，不设可配。
    async mergeExportTodayTomorrow() {
      // D4 在飞防重 + P11-25（D3）反向闸：单飞早退（按钮 :disabled 是第一道闸，这里兜连点竞态）；
      // 并入 _copying——单日导出在飞同样早退，与 copyPlanText 入口 _copying||mergingExport 对称成硬互斥
      //（_copying 非响应式，模板置灰只是兜底视觉闸，真闸在这一行入口早退）
      if (this.mergingExport || this._copying) return
      // 与本页 X-4 纪律同源：429 冷却期内不再给这把限流桶续命（只读既有 retryLock，不新增闸门状态）
      if (this.retryCoolingBlocked()) return
      // 上限钉死 2 天：今天 + 明天（写死，不设可配——防把导出做成可刷请求的口子）
      // P11-25（D2）：单基准派生两天——旧写法 todayStr() 与 newToday()+1 两次取墙上时钟，
      // 毫秒级跨午夜窗口会让 days 变成 ['新今天','明天'] 同日两段（审计轮11 #2）
      const base = this.newToday()
      const t2 = new Date(base)
      t2.setDate(t2.getDate() + 1)
      const days = [this.fmtDate(base), this.fmtDate(t2)]
      // 每发打上自己的日期标签再进 Promise.all：裸 Promise.all 只回第一个 rejection，分不清哪天挂了，
      // D5 的失败提示要点名日期，必须逐发认领成败
      const pullOfDay = (date) => getMerchantPickupPlan({ date }).then(
        (res) => ({ date, res }),
        (err) => ({ date, err })
      )
      this.mergingExport = true
      try {
        const pulls = await Promise.all([pullOfDay(days[0]), pullOfDay(days[1])])
        const failed = pulls.filter((p) => p.err)
        if (failed.length) {
          // 401：请求层已统一清态回登录页（含「请先登录」toast），本页不叠第二枚 toast（照 loadPlan 的 401 支）
          if (failed.some((p) => p.err && p.err.code === 401)) return
          // P11-25（D1）：429 单独起读侧冷却闸（照 loadPlan 429 支同款 startRetryLock）——
          // 本路径原先只区分 401，429 落 generic 失败提示不起闸，连点合并导出会持续给
          // pickup-plan 读桶（30/60s，同桶挂着 P11-21 工作台备货徽标）续命
          const hit429 = failed.find((p) => p.err && p.err.code === 429)
          if (hit429) {
            this.startRetryLock(hit429.err)
            // P11-26（D5）：429 与 generic 失败支同落 copyHint 常驻行（toast 2s 即逝，冷却文案常驻可见）
            this.copyHint = coolingFullText('合并导出', this.retryLock)
            this.copyOk = false
            uni.showToast({ title: coolingFullText('合并导出', this.retryLock), icon: 'none', duration: 2000 })
            return
          }
          // D5 诚实失败：点名失败日期（N 以日期落地，与分段日期头同源），绝不半份复制——
          // 整段 early return，走不到下面的 setClipboardData
          const failMsg = '合并导出失败：' + failed.map((p) => p.date).join('、') + ' 数据获取失败，请逐日导出'
          this.copyHint = failMsg
          this.copyOk = false
          uni.showToast({ title: failMsg, icon: 'none', duration: 2000 })
          return
        }
        // 每段：日期头 + 该日 buildPlanText 同构内容（与单日导出同一生成函数）+ 该日合计行；
        // 该日无组 → 补「该日无待备货」（与本页空态文案逐字同源），裸日期头会像漏渲染
        const segments = pulls.map((p) => {
          const data = (p.res && p.res.data) || {}
          // 生效日期以后端回显为准（回显缺失才退请求值，照 loadPlan 的同一优先级）
          const date = String(data.date || p.date)
          const groups = Array.isArray(data.groups) ? data.groups : []
          const totals = this.totalsOfGroups(groups)
          let seg = '【' + date + '】'
          const body = this.buildPlanText(date, groups)
          seg += body ? '\n' + body : '\n该日无待备货'
          if (totals) seg += '\n合计：' + totals.storeCount + ' 店 ' + totals.orderCount + ' 单'
          return seg
        })
        const text = segments.join('\n\n')
        // 复制路径与单日导出同一条：uni.setClipboardData({ showToast:false })，成功/失败都落 copyHint 常驻行。
        // 复制失败不展开 textarea：里面是单日文本，长按抄到的会和剪贴板缺的两日内容对不上，改指「逐日导出」
        await uni.setClipboardData({ data: text, showToast: false })
        this.copyHint = '已复制到剪贴板，可粘贴核对'
        this.copyOk = true
        uni.showToast({ title: '已复制', icon: 'none' })
      } catch (e) {
        this.copyHint = '复制失败，请改用逐日导出'
        this.copyOk = false
        uni.showToast({ title: this.copyHint, icon: 'none', duration: 2000 })
      } finally {
        this.mergingExport = false
      }
    },
    // ==================== 渲染辅助 ====================
    storeNameOf(g) {
      // storeId 为 NULL 的组后端已命名「未指定自提点」，这里再兜一层：拿到 null/空串不能渲染成空白
      return (g && (g.storeName || '未指定自提点')) || '未指定自提点'
    },
    itemsOf(g) {
      return (g && Array.isArray(g.items)) ? g.items : []
    },
    countOf(v) {
      const n = Number(v)
      return Number.isFinite(n) ? n : 0
    },
    // ==================== 跳转 ====================
    goOrders() {
      // 传给明细页的必须是「本页当前正在查的那枚日期」，故与 stepDay 同优先级取基准：
      // 在途未回显时 effectiveDate 还是上一轮的日期，照它传会把明细页带到错的日期上
      // 两者都没有（首屏就没成功）才传空串 = 明细页按它的口径走「不限日期」，页内不猜日期
      uni.navigateTo({ url: '/pages/plan-orders/plan-orders?date=' + encodeURIComponent(this.queryDate || this.effectiveDate || '') })
    },
    goWorkspace() {
      uni.reLaunch({ url: '/pages/workspace/workspace' })
    },
    // ==================== 429 冷却（照 dishes.vue 的「429 冷却」一节，同 login.vue 的 loginLock 秒级禁用范式） ====================
    startRetryLock(err) {
      this.stopRetryLock()
      // FE-5：闸门真值改存墙上时钟锚点，秒数只由它派生（形状照 verify.vue 的
      // 「retryLockUntil = Date.now() + retrySecondsOf(...) * 1000」+ 立刻取一次派生值）。
      // 秒数唯一出处仍是 api 层 retrySecondsOf（回落档 RETRY_COOLING_SECONDS 一字未动），页内零推算。
      this.retryLockUntil = Date.now() + retrySecondsOf(err, RETRY_COOLING_SECONDS) * 1000
      this.retryLock = this.retryLockRemaining()
      this.retryLockTimer = setInterval(() => {
        // tick 只换算派生值，不再有 -- 自减：后台标签页把 interval 压慢时，回来那一次 tick
        // 直接从墙上时钟重算，读数与真实剩余一致（改前是「少了几十秒」的那一类偏差）
        this.retryLock = this.retryLockRemaining()
        if (this.retryLock <= 0) this.stopRetryLock()
      }, 1000)
    },
    // 锚点 → 剩余秒数：只从墙上时钟现算，到期回 0（0 同时是模板冷却行与各处闸门隐掉冷却态的判据）。
    // 屏上的数（retryPillText）、retryCoolingBlocked 的判定、onShow 的闸门用的是同一个来源，
    // 不存在「两处数互相矛盾」
    retryLockRemaining() {
      if (!(this.retryLockUntil > 0)) return 0
      return Math.max(0, Math.ceil((this.retryLockUntil - Date.now()) / 1000))
    },
    stopRetryLock() {
      if (this.retryLockTimer) { clearInterval(this.retryLockTimer); this.retryLockTimer = null }
      // FE-5：锚点与读数成对归零（残值会让下一实例的闸门/读数从上一实例那里读出来）
      this.retryLockUntil = 0
      this.retryLock = 0
    },
    // ==================== H5 页面滚轮兜底 ====================
    // #ifdef H5
    // 两道守卫缺一不可：
    // ① 栈顶守卫：监听挂在 document 上，而 navigateTo 不触发上一页 onUnload —— 进明细页后本页 handler
    //    仍挂着，两份 handler 同时驱动 body.scrollTop 会让滚轮一次滚两倍。
    // ② 弹层放行：弹层（含本页可能出现的 picker/modal/toast）打开时滚轮该归弹层，不能 preventDefault 去滚背景；
    //    textarea/input 同列表内——「复制失败→长按只读文本框手抄」是指定的兜底通道，
    //    滚轮压在它上面时若被页面 preventDefault 抢走，选中/滚动都受影响，等于兜底通道自己先不可用。
    //    末尾的 uni-textarea/uni-input 是 H5 自定义元素「壳」：closest('textarea') 匹配不到 <uni-textarea>
    //    （标签名是 UNI-TEXTAREA），指针落在只读文本框的边框/内边距区时滚轮仍会被页面抢走，故壳也要放行。
    onPageWheel(e) {
      // getCurrentPages 在卸载竞态下可能拿不到栈，拿不到就不接管滚动——绝不能在这里 preventDefault 把滚轮吞掉
      let pages = []
      try {
        pages = getCurrentPages() || []
      } catch (err) {
        return
      }
      if (!pages.length || (pages[pages.length - 1] && pages[pages.length - 1].route) !== PAGE_ROUTE) return
      const t = e.target
      const el = t && t.nodeType === 1 ? t : (t && t.parentElement)
      if (el && typeof el.closest === 'function'
        && el.closest('.uni-actionsheet, .uni-modal, .uni-toast, .uni-sample-toast, .uni-picker-container, textarea, input, uni-textarea, uni-input')) {
        return
      }
      e.preventDefault()
      document.body.scrollTop += e.deltaY
    }
    // #endif
  }
}
</script>

<style scoped>
/* P9-1/P9-2 双主题（契约 §0，docs/九期规划/P9-1-P9-2-双主题与排版精修契约.md）：色值全部走 var(--c-*)，
   两组变量定义在 App.vue 的 :root（浅=鲜蔬集市绿系暖底白卡，默认）/:root.dark（深=暗色控制台蓝系黑底暗卡）；
   .card/.guide-card/.btn-main/.error-row 等公共类在 styles/common.css 同走 var()。
   字面值只留特殊档：成功实底（--c-ok）上的近黑字 #0A0A0B 与主色底上的白字 #FFFFFF（两主题同值，不随主题换色） */

/* ==================== 1. 日期条 ==================== */
.date-card { margin-top: 24rpx; padding: 20rpx 24rpx; }
/* 字段名标签：与 plan-orders 的 .picker-label 同一档（26rpx/#6F6F76），日期条不再是个裸日期 */
/* baseline：字段名与右侧「默认明天」是两档字号并排，按基线对齐才不会一小一大上下飘 */
.date-field-row { display: flex; align-items: baseline; margin-bottom: 12rpx; }
.date-field-label { font-size: 26rpx; color: var(--c-text-3); line-height: 1.4; }
/* 默认口径旁注：比字段名小一档的灰字（22rpx/#5A5A60，同本页 .guide-tip 的字号与 .plan-empty-line 的灰），
   只做标注、不承接任何交互（改日期仍走下面的步进/今天按钮） */
.date-default-hint { margin-left: 8rpx; font-size: 22rpx; color: var(--c-text-4); line-height: 1.4; }
.date-row { display: flex; align-items: center; gap: 16rpx; }
/* 胶囊按钮：view + 12rpx 24rpx 内边距（原 8rpx 上下偏薄），四枚入口同一形状 */
.date-step {
  flex-shrink: 0; text-align: center;
  font-size: 26rpx; font-weight: 600; color: var(--c-primary);
  background-color: var(--c-card); border: 1rpx solid var(--c-primary); border-radius: 999rpx;
  padding: 12rpx 24rpx; line-height: 1.4;
}
/* 按下反馈（hover-class 目标，date-step / date-quick / plan-entry 共用）：
   移动端没有 :hover，靠 uni-app 的 hover-class 才有这一态 */
.pill-hover { color: var(--c-primary); background-color: var(--c-primary-soft); border-color: var(--c-primary); }
.date-current {
  flex: 1; min-width: 0; text-align: center;
  font-size: 32rpx; font-weight: 700; color: var(--c-text); line-height: 1.4;
  font-variant-numeric: tabular-nums;
  overflow: hidden; text-overflow: ellipsis; white-space: nowrap;
}
.date-sub-row { display: flex; align-items: center; justify-content: space-between; gap: 16rpx; margin-top: 16rpx; }
/* 直选日期 picker 壳（P11-8 片②）：只负责不参与挤压，胶囊形状由内层 .plan-entry 承担（零新形状） */
.date-pick-picker { flex-shrink: 0; }
/* 「今天」「看明细」与上一排步进钮同形：同一文件里已有一套胶囊设计语言，不另起炉灶 */
.date-quick {
  flex-shrink: 0; text-align: center;
  font-size: 26rpx; color: var(--c-text-2); line-height: 1.4;
  background-color: var(--c-card); border: 1rpx solid var(--c-primary); border-radius: 999rpx;
  padding: 12rpx 24rpx;
}
.plan-entry {
  flex-shrink: 0; text-align: center;
  font-size: 26rpx; font-weight: 600; color: var(--c-primary); line-height: 1.4;
  background-color: var(--c-card); border: 1rpx solid var(--c-primary); border-radius: 999rpx;
  padding: 12rpx 24rpx;
}

/* ==================== 2. 加载中 ==================== */
.loading-card { display: flex; justify-content: center; }
.loading-text { font-size: 26rpx; color: var(--c-text-3); line-height: 1.6; }

/* ==================== 3. 错误态（两层式：人话主文案 + 后端原文小字） ==================== */
.error-lead { font-size: 28rpx; font-weight: 600; color: var(--c-text); line-height: 1.5; text-align: center; }
.guide-tip { font-size: 22rpx; color: var(--c-danger); opacity: .75; line-height: 1.5; text-align: center; }
/* 429 冷却中的重试：同一枚按钮的形状，置灰 + 不可点（点击已在模板里按 retryLock 分流） */
.error-retry-cooling { color: var(--c-text-4); border-color: var(--c-border); }

/* ==================== 4. 空态 ==================== */
.empty-card { display: flex; flex-direction: column; align-items: center; }
.empty-actions { display: flex; justify-content: center; gap: 16rpx; }
/* P11-4 片②（D7）顺延探测入口行：链接语义照公共 .guide-link（26rpx/600/主色），整行扩命中区，
   并挂 pill-hover 给按下反馈（同日期条胶囊的 hover 态）；「›」箭头与 .plan-entry 的「看明细 ›」同形 */
.empty-probe-row { margin-top: 4rpx; padding: 8rpx 24rpx; border-radius: 12rpx; }
.empty-probe-entry { font-size: 26rpx; font-weight: 600; color: var(--c-primary); line-height: 1.5; }
/* （D9）probe 探明近两日全空的诚实补文案：muted 灰小字（同 .plan-empty-line / .date-default-hint 档），
   只陈述不承接交互 */
.empty-probe-none { margin-top: 4rpx; padding: 4rpx 24rpx; font-size: 24rpx; color: var(--c-text-4); line-height: 1.5; }

/* ==================== 5. 组卡片 ==================== */
.group-card { padding: 20rpx 24rpx; }
.group-head {
  display: flex; align-items: center; gap: 16rpx;
  padding-bottom: 16rpx; border-bottom: 1rpx solid var(--c-border);
}
.group-store {
  flex: 1; min-width: 0;
  font-size: 30rpx; font-weight: 700; color: var(--c-text); line-height: 1.4;
  overflow: hidden; text-overflow: ellipsis; white-space: nowrap;
}
.group-count {
  flex-shrink: 0; font-size: 22rpx; font-weight: 600; color: var(--c-primary);
  background-color: var(--c-primary-soft); border-radius: 8rpx; padding: 4rpx 14rpx; line-height: 1.4;
}
.plan-line { display: flex; align-items: baseline; gap: 16rpx; padding: 16rpx 0; }
.plan-line + .plan-line { border-top: 1rpx solid var(--c-fill); }
.plan-name {
  flex: 1; min-width: 0;
  font-size: 28rpx; color: var(--c-text); line-height: 1.5;
  overflow: hidden; text-overflow: ellipsis; white-space: nowrap;
}
.plan-qty {
  flex-shrink: 0; font-size: 28rpx; font-weight: 700; color: var(--c-text); line-height: 1.5;
  text-align: right; font-variant-numeric: tabular-nums;
}
.plan-empty-line { font-size: 24rpx; color: var(--c-text-4); line-height: 1.5; }

/* P11-22（D1）合计行：组卡上方的纯展示汇总（非交互，不给 hover/按下态），复用 .card 壳只收窄内边距 */
.totals-card { display: flex; align-items: baseline; padding: 16rpx 24rpx; }
.totals-text {
  font-size: 26rpx; font-weight: 600; color: var(--c-text-2); line-height: 1.5;
  font-variant-numeric: tabular-nums;
}

/* ==================== 6. 导出文本 ==================== */
.export-card { display: flex; flex-direction: column; align-items: center; gap: 12rpx; }
/* P11-22（D3/D4）合并导出钮行：两钮并排等宽（.btn-main 的 width:100% 让位给 flex-basis:0%），
   gap 沿用本卡 12rpx 呼吸档 */
.export-actions { display: flex; align-self: stretch; gap: 12rpx; }
/* 合并钮文案比单日钮长一倍多：降一档字号（26rpx，同 .date-step/.date-quick 档）保证并排不换行 */
.export-btn-merge { font-size: 26rpx; }
.export-toggle { padding: 4rpx 8rpx; }
.export-toggle-text { font-size: 24rpx; font-weight: 600; color: var(--c-primary); }
.copy-hint {
  align-self: stretch; font-size: 22rpx; color: var(--c-danger); line-height: 1.5; text-align: center;
}
/* 复制成功的常驻复核行：与失败提示同一行位，但不穿失败那身红 */
.copy-hint-ok { color: var(--c-text-2); }
.export-textarea {
  width: 100%; min-height: 260rpx; box-sizing: border-box;
  background-color: var(--c-fill); border-radius: 12rpx; padding: 16rpx;
  font-size: 24rpx; color: var(--c-text); line-height: 1.6;
}

.page-bottom-space { height: 60rpx; }
</style>

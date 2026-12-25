<template>
  <div class="console-shell">
    <!-- P12-3 壳：侧栏 + 顶栏 + 内容区；登录页不显示壳 -->
    <aside v-if="showChrome" class="console-side" :class="{ 'side-collapsed': sideCollapsed }">
      <div class="side-brand">
        <div class="brand-mark">鲜</div>
        <div class="side-brand-text side-label">
          <span class="brand-name">生鲜商家端</span><span class="brand-fresh">·鲜</span>
        </div>
      </div>
      <nav class="side-nav">
        <router-link to="/workspace" class="nav-link" :class="{ active: isActive('/workspace') }">
          <span class="side-ico" aria-hidden="true">
            <svg viewBox="0 0 24 24" width="16" height="16" stroke="currentColor" stroke-width="2" fill="none" stroke-linecap="round" stroke-linejoin="round">
              <rect x="3" y="3" width="7" height="7"></rect>
              <rect x="14" y="3" width="7" height="7"></rect>
              <rect x="14" y="14" width="7" height="7"></rect>
              <rect x="3" y="14" width="7" height="7"></rect>
            </svg>
          </span>
          <span class="side-label">工作台</span>
        </router-link>
        <!-- P12-3 第二批：商品管理（/dishes 与其下的新增/编辑页一并高亮） -->
        <router-link to="/dishes" class="nav-link" :class="{ active: isActive('/dishes') || inDishes }">
          <span class="side-ico" aria-hidden="true">
            <svg viewBox="0 0 24 24" width="16" height="16" stroke="currentColor" stroke-width="2" fill="none" stroke-linecap="round" stroke-linejoin="round">
              <path d="M6 2 3 6v14a2 2 0 0 0 2 2h14a2 2 0 0 0 2-2V6l-3-4z"></path>
              <line x1="3" y1="6" x2="21" y2="6"></line>
              <path d="M16 10a4 4 0 0 1-8 0"></path>
            </svg>
          </span>
          <span class="side-label">商品管理</span>
        </router-link>
        <!-- P12-3 第三批：备货单（只读）与供货明细（含缺货登记） -->
        <router-link to="/pickup-plan" class="nav-link" :class="{ active: isActive('/pickup-plan') }">
          <span class="side-ico" aria-hidden="true">
            <svg viewBox="0 0 24 24" width="16" height="16" stroke="currentColor" stroke-width="2" fill="none" stroke-linecap="round" stroke-linejoin="round">
              <path d="M21 16V8a2 2 0 0 0-1-1.73l-7-4a2 2 0 0 0-2 0l-7 4A2 2 0 0 0 3 8v8a2 2 0 0 0 1 1.73l7 4a2 2 0 0 0 2 0l7-4A2 2 0 0 0 21 16z"></path>
              <polyline points="3.27 6.96 12 12.01 20.73 6.96"></polyline>
              <line x1="12" y1="22.08" x2="12" y2="12"></line>
            </svg>
          </span>
          <span class="side-label">备货单</span>
        </router-link>
        <router-link to="/plan-orders" class="nav-link" :class="{ active: isActive('/plan-orders') }">
          <span class="side-ico" aria-hidden="true">
            <svg viewBox="0 0 24 24" width="16" height="16" stroke="currentColor" stroke-width="2" fill="none" stroke-linecap="round" stroke-linejoin="round">
              <line x1="8" y1="6" x2="21" y2="6"></line>
              <line x1="8" y1="12" x2="21" y2="12"></line>
              <line x1="8" y1="18" x2="21" y2="18"></line>
              <line x1="3" y1="6" x2="3.01" y2="6"></line>
              <line x1="3" y1="12" x2="3.01" y2="12"></line>
              <line x1="3" y1="18" x2="3.01" y2="18"></line>
            </svg>
          </span>
          <span class="side-label">供货明细</span>
        </router-link>
        <!-- P12-3 第四批：数据看板（只读）与营销参与态（只读，无报名口） -->
        <router-link to="/dashboard" class="nav-link" :class="{ active: isActive('/dashboard') }">
          <span class="side-ico" aria-hidden="true">
            <svg viewBox="0 0 24 24" width="16" height="16" stroke="currentColor" stroke-width="2" fill="none" stroke-linecap="round" stroke-linejoin="round">
              <line x1="18" y1="20" x2="18" y2="10"></line>
              <line x1="12" y1="20" x2="12" y2="4"></line>
              <line x1="6" y1="20" x2="6" y2="14"></line>
            </svg>
          </span>
          <span class="side-label">数据看板</span>
        </router-link>
        <router-link to="/marketing" class="nav-link" :class="{ active: isActive('/marketing') }">
          <span class="side-ico" aria-hidden="true">
            <svg viewBox="0 0 24 24" width="16" height="16" stroke="currentColor" stroke-width="2" fill="none" stroke-linecap="round" stroke-linejoin="round">
              <polyline points="23 6 13.5 15.5 8.5 10.5 1 18"></polyline>
              <polyline points="17 6 23 6 23 12"></polyline>
            </svg>
          </span>
          <span class="side-label">营销参与态</span>
        </router-link>
        <!-- P12-3 第五批：结算账单（只读）与评价管理（含回复） -->
        <router-link to="/settlements" class="nav-link" :class="{ active: isActive('/settlements') }">
          <span class="side-ico" aria-hidden="true">
            <svg viewBox="0 0 24 24" width="16" height="16" stroke="currentColor" stroke-width="2" fill="none" stroke-linecap="round" stroke-linejoin="round">
              <rect x="1" y="4" width="22" height="16" rx="2" ry="2"></rect>
              <line x1="1" y1="10" x2="23" y2="10"></line>
            </svg>
          </span>
          <span class="side-label">结算账单</span>
        </router-link>
        <router-link to="/reviews" class="nav-link" :class="{ active: isActive('/reviews') }">
          <span class="side-ico" aria-hidden="true">
            <svg viewBox="0 0 24 24" width="16" height="16" stroke="currentColor" stroke-width="2" fill="none" stroke-linecap="round" stroke-linejoin="round">
              <path d="M21 15a2 2 0 0 1-2 2H7l-4 4V5a2 2 0 0 1 2-2h14a2 2 0 0 1 2 2z"></path>
            </svg>
          </span>
          <span class="side-label">评价管理</span>
        </router-link>
      </nav>
      <div class="side-user">
        <div class="side-avatar">鲜</div>
        <div class="side-user-meta side-label">
          <span class="side-user-name">{{ merchantName || '商家账号' }}</span>
        </div>
        <el-button size="small" @click="onLogout">退出登录</el-button>
      </div>
    </aside>
    <div class="console-main">
      <header v-if="showChrome" class="console-topbar">
        <button type="button" class="side-toggle" :title="sideCollapsed ? '展开侧栏' : '收起侧栏'" @click="toggleSide">
          <svg viewBox="0 0 24 24" width="16" height="16" stroke="currentColor" stroke-width="2" fill="none" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">
            <line x1="3" y1="6" x2="21" y2="6"></line>
            <line x1="3" y1="12" x2="21" y2="12"></line>
            <line x1="3" y1="18" x2="21" y2="18"></line>
          </svg>
        </button>
        <el-button size="small" class="theme-toggle" :title="webTheme === 'dark' ? '切换到浅色主题' : '切换到深色主题'" @click="toggleWebTheme">
          <!-- 图标显示点击后进入的主题：浅色档→月亮，深色档→太阳 -->
          <svg v-if="webTheme === 'light'" viewBox="0 0 24 24" width="14" height="14" stroke="currentColor" stroke-width="2" fill="none" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">
            <path d="M21 12.79A9 9 0 1 1 11.21 3 7 7 0 0 0 21 12.79z"></path>
          </svg>
          <svg v-else viewBox="0 0 24 24" width="14" height="14" stroke="currentColor" stroke-width="2" fill="none" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">
            <circle cx="12" cy="12" r="5"></circle>
            <line x1="12" y1="1" x2="12" y2="3"></line>
            <line x1="12" y1="21" x2="12" y2="23"></line>
            <line x1="4.22" y1="4.22" x2="5.64" y2="5.64"></line>
            <line x1="18.36" y1="18.36" x2="19.78" y2="19.78"></line>
            <line x1="1" y1="12" x2="3" y2="12"></line>
            <line x1="21" y1="12" x2="23" y2="12"></line>
            <line x1="4.22" y1="19.78" x2="5.64" y2="18.36"></line>
            <line x1="18.36" y1="5.64" x2="19.78" y2="4.22"></line>
          </svg>
        </el-button>
        <div class="topbar-capsules">
          <el-tag type="success" effect="plain" size="small" class="tag-merchant">商家端</el-tag>
        </div>
      </header>
      <main class="console-content" :class="{ 'content-full': !showChrome }">
        <router-view />
      </main>
    </div>
  </div>
</template>

<script setup>
// P12-3 商家网页版外壳：侧栏（工作台 + 商品管理 + 备货单 + 供货明细 + 数据看板 + 营销参与态 + 结算账单 + 评价管理）+ 顶栏（主题切换 + 商家端标签）+ 路由出口
// 403 全局出口照 front-admin：只提示换账号，不清 token 不自动跳登录
import { computed, onBeforeUnmount, onMounted, ref, watch } from 'vue'
import { useRoute } from 'vue-router'
import { ElMessageBox } from 'element-plus'
import { getMerchantMe, getStoredToken, logout, setForbiddenHandler } from './api'

const route = useRoute()
const showChrome = computed(() => route.path !== '/login')
const isActive = (path) => route.path === path
// P12-3 第二批：/dishes 下挂的新增与编辑页也点亮「商品管理」
const inDishes = computed(() => route.path.indexOf('/dishes/') === 0)
const onLogout = () => logout()

const sideCollapsed = ref(false)
const toggleSide = () => {
  sideCollapsed.value = !sideCollapsed.value
}

// —— 主题读数（键 merchant_web_theme；切换唯一入口 window.__setMerchantWebTheme）——
function readWebTheme() {
  try {
    return localStorage.getItem('merchant_web_theme') === 'dark' ? 'dark' : 'light'
  } catch (e) {
    return 'light'
  }
}
const webTheme = ref(readWebTheme())
const toggleWebTheme = () => {
  webTheme.value = window.__setMerchantWebTheme(webTheme.value === 'dark' ? 'light' : 'dark')
}
const syncWebTheme = () => {
  webTheme.value = readWebTheme()
}
onMounted(() => window.addEventListener('merchant-web-theme-change', syncWebTheme))
onBeforeUnmount(() => window.removeEventListener('merchant-web-theme-change', syncWebTheme))

// 侧栏底部商家名（静默加载，失败显示占位，不干扰页面）
const merchantName = ref('')
const loadMerchantName = async () => {
  if (!getStoredToken()) {
    merchantName.value = ''
    return
  }
  try {
    const res = await getMerchantMe()
    const me = (res && res.data) || {}
    merchantName.value = typeof me.name === 'string' ? me.name : ''
  } catch (e) {
    // 401 已由 api 层跳登录；其余失败静默保留占位名
  }
}
onMounted(loadMerchantName)
watch(() => route.path, (p) => {
  if (p !== '/login') loadMerchantName()
})

// 403 全局出口（照 front-admin 同构）
let forbiddenPrompting = false
let forbiddenPromptedPath = ''
watch(() => route.path, () => {
  forbiddenPromptedPath = ''
})
setForbiddenHandler((payload) => {
  const path = route.path
  // 登录页自身有 403 引导态（showForbidden），不在登录页再叠一层全局弹框
  if (path === '/login') return
  if (forbiddenPrompting || forbiddenPromptedPath === path) return
  forbiddenPrompting = true
  forbiddenPromptedPath = path
  ElMessageBox.confirm(
    '后端原文：' + ((payload && payload.message) || '无权限访问') + '\n\n'
      + '当前商家账号没有该功能的访问权限。可以退出登录后换用有权限的账号，或联系平台确认商家状态。',
    '没有访问权限',
    {
      type: 'warning',
      confirmButtonText: '退出登录',
      cancelButtonText: '留在本页',
      closeOnClickModal: false,
      distinguishCancelAndClose: true,
      customClass: 'mw-confirm'
    }
  ).then(() => { logout() }).catch(() => {}).finally(() => { forbiddenPrompting = false })
})
</script>

<style>
/* ===== P12-3 商家网页版双主题变量层（:root / html.dark 同名成对） =====
   浅色档主色 #0F7B4A 商家端绿，深色档 #3B82F6；
   EP 中性面深色覆盖照八期暗色控制台口径。 */
:root {
  /* 主色 + 梯度（EP 白混口径：light-N = mix(white, primary, N*10%)） */
  --el-color-primary: #0F7B4A;
  --el-color-primary-light-3: #57A380;
  --el-color-primary-light-5: #87BDA5;
  --el-color-primary-light-7: #B7D7C9;
  --el-color-primary-light-8: #CFE5DB;
  --el-color-primary-light-9: #E7F2ED;
  --el-color-primary-dark-2: #0C623B;
  /* 成功/警告/危险/信息：与 EP 默认同族（双组同值） */
  --el-color-success: #22C55E;
  --el-color-success-light-3: #64D68E;
  --el-color-success-light-5: #91E2AF;
  --el-color-success-light-7: #BDEECF;
  --el-color-success-light-8: #D3F3DF;
  --el-color-success-light-9: #E9F9EF;
  --el-color-success-dark-2: #1B9E4B;
  --el-color-warning: #D97706;
  --el-color-warning-light-3: #E4A051;
  --el-color-warning-light-5: #ECBB83;
  --el-color-warning-light-7: #F4D6B4;
  --el-color-warning-light-8: #F7E4CD;
  --el-color-warning-light-9: #FBF1E6;
  --el-color-warning-dark-2: #B45309;
  --el-color-danger: #EF4444;
  --el-color-danger-light-3: #F47C7C;
  --el-color-danger-light-5: #F7A2A2;
  --el-color-danger-light-7: #FAC7C7;
  --el-color-danger-light-8: #FCDADA;
  --el-color-danger-light-9: #FDECEC;
  --el-color-danger-dark-2: #BF3636;
  --el-color-error: #EF4444;
  --el-color-error-light-3: #F47C7C;
  --el-color-error-light-5: #F7A2A2;
  --el-color-error-light-7: #FAC7C7;
  --el-color-error-light-8: #FCDADA;
  --el-color-error-light-9: #FDECEC;
  --el-color-error-dark-2: #BF3636;
  --el-color-info: #909399;
  --el-color-info-light-3: #B1B3B8;
  --el-color-info-light-5: #C8C9CC;
  --el-color-info-light-7: #DEDFE0;
  --el-color-info-light-8: #E9E9EB;
  --el-color-info-light-9: #F4F4F5;
  --el-color-info-dark-2: #73767A;
  --el-border-radius-base: 8px;
  --el-border-radius-small: 6px;
  /* 壳层变量族（--mw-*）浅值 */
  --mw-bg: #F5F7FA;
  --mw-border: #E4E7ED;
  --mw-side-bg: #FFFFFF;
  --mw-side-border: #E4E7ED;
  --mw-side-text: #303133;
  --mw-side-text-2: #606266;
  --mw-card: #FFFFFF;
  --mw-card-soft: #F5F7FA;
  --mw-warn-bg: #FDF6EC;
  --mw-warn-text: #B45309;
  --mw-danger-bg: #FEF0F0;
  --mw-danger-text: #C81E1E;
  --mw-ok-bg: #E9F9EF;
  --mw-ok-text: #15803D;
  --mw-warn-border: #E4A051;
  --mw-ok-border: #64D68E;
  --mw-danger-border: #F47C7C;
  --mw-active-bg: #E7F2ED;
  --mw-border-hover: #C0C4CC;
  /* 登录页品牌门厅渐变（浅色档同为深色门厅） */
  --mw-login-grad-0: #06201A;
  --mw-login-grad-1: #0B3D26;
  --mw-login-grad-2: #126B43;
  --mw-login-accent: #86D7AE;
  /* 滚动条 */
  --mw-scroll-thumb: #CDD0D6;
  --mw-scroll-thumb-hover: #A8ABB2;
}
html.dark {
  --el-color-primary: #3B82F6;
  --el-color-primary-light-3: #6EA8FE;
  --el-color-primary-light-5: #9DC0FB;
  --el-color-primary-light-7: #CEDDFF;
  --el-color-primary-light-8: #DAE5FF;
  --el-color-primary-light-9: #E7EEFF;
  --el-color-primary-dark-2: #2563EB;
  --el-color-success: #22C55E;
  --el-color-success-light-3: #64D68E;
  --el-color-success-light-5: #91E2AF;
  --el-color-success-light-7: #BDEECF;
  --el-color-success-light-8: #D3F3DF;
  --el-color-success-light-9: #E9F9EF;
  --el-color-success-dark-2: #1B9E4B;
  --el-color-warning: #D97706;
  --el-color-warning-light-3: #E4A051;
  --el-color-warning-light-5: #ECBB83;
  --el-color-warning-light-7: #F4D6B4;
  --el-color-warning-light-8: #F7E4CD;
  --el-color-warning-light-9: #FBF1E6;
  --el-color-warning-dark-2: #B45309;
  --el-color-danger: #EF4444;
  --el-color-danger-light-3: #F47C7C;
  --el-color-danger-light-5: #F7A2A2;
  --el-color-danger-light-7: #FAC7C7;
  --el-color-danger-light-8: #FCDADA;
  --el-color-danger-light-9: #FDECEC;
  --el-color-danger-dark-2: #BF3636;
  --el-color-error: #EF4444;
  --el-color-error-light-3: #F47C7C;
  --el-color-error-light-5: #F7A2A2;
  --el-color-error-light-7: #FAC7C7;
  --el-color-error-light-8: #FCDADA;
  --el-color-error-light-9: #FDECEC;
  --el-color-error-dark-2: #BF3636;
  --el-color-info: #6F6F76;
  --el-color-info-light-3: #98989E;
  --el-color-info-light-5: #B4B4BA;
  --el-color-info-light-7: #D0D0D6;
  --el-color-info-light-8: #E0E0E4;
  --el-color-info-light-9: #ECECF0;
  --el-color-info-dark-2: #57575E;
  /* 暗色中性面 */
  --el-bg-color: #1B1B1D;
  --el-bg-color-overlay: #202023;
  --el-bg-color-page: #0A0A0B;
  --el-border-color: #2A2A2D;
  --el-border-color-light: #262629;
  --el-border-color-lighter: #232326;
  --el-border-color-extra-light: #1F1F22;
  --el-border-color-dark: #34343A;
  --el-border-color-darker: #3C3C42;
  --el-text-color-primary: #F2F2F2;
  --el-text-color-regular: #D6D6D9;
  --el-text-color-secondary: #A6A6AA;
  --el-text-color-placeholder: #85858B;
  --el-text-color-disabled: #6F6F76;
  --el-fill-color: #262629;
  --el-fill-color-light: #202023;
  --el-fill-color-lighter: #1B1B1D;
  --el-fill-color-extra-light: #0A0A0B;
  --el-fill-color-dark: #262629;
  --el-fill-color-darker: #2A2A2D;
  --el-fill-color-blank: #1B1B1D;
  --el-border-radius-base: 8px;
  --el-border-radius-small: 6px;
  --el-table-header-bg-color: #202023;
  --el-table-header-text-color: #A6A6AA;
  --el-table-border-color: #2A2A2D;
  --el-table-row-hover-bg-color: #262629;
  /* 壳层变量族深值 */
  --mw-bg: #0A0A0B;
  --mw-border: #2A2A2D;
  --mw-side-bg: #111113;
  --mw-side-border: #232326;
  --mw-side-text: #F2F2F2;
  --mw-side-text-2: #A6A6AA;
  --mw-card: #1B1B1D;
  --mw-card-soft: #202023;
  --mw-warn-bg: #2A2410;
  --mw-warn-text: #E7C868;
  --mw-danger-bg: #2C1517;
  --mw-danger-text: #FCA5A5;
  --mw-ok-bg: #10241A;
  --mw-ok-text: #22C55E;
  --mw-warn-border: #4A3B14;
  --mw-ok-border: #1C3A2C;
  --mw-danger-border: #4A2224;
  --mw-active-bg: #142743;
  --mw-border-hover: #4A4A50;
  --mw-login-grad-0: #05070D;
  --mw-login-grad-1: #0E1B33;
  --mw-login-grad-2: #16305C;
  --mw-login-accent: #9DC0FB;
  --mw-scroll-thumb: #3F3F46;
  --mw-scroll-thumb-hover: #52525B;
}
* {
  box-sizing: border-box;
}
body {
  margin: 0;
  background: var(--mw-bg);
  font-family: 'Helvetica Neue', Helvetica, Arial, 'PingFang SC', 'Microsoft YaHei', sans-serif;
  color: var(--el-text-color-primary);
}
/* ---- 壳：左侧边栏 + 右列（顶栏 + 内容区） ---- */
.console-shell {
  display: flex;
  height: 100vh;
  background: var(--mw-bg);
}
.console-side {
  width: 240px;
  flex-shrink: 0;
  display: flex;
  flex-direction: column;
  background: var(--mw-side-bg);
  border-right: 1px solid var(--mw-side-border);
  overflow: hidden;
}
.side-brand {
  display: flex;
  align-items: center;
  gap: 10px;
  padding: 16px 14px;
  flex-shrink: 0;
}
.brand-mark {
  width: 40px;
  height: 40px;
  border-radius: 10px;
  background: var(--el-color-primary);
  color: #FFFFFF;
  font-size: 20px;
  font-weight: 700;
  display: flex;
  align-items: center;
  justify-content: center;
  flex-shrink: 0;
}
.side-brand-text {
  display: flex;
  align-items: baseline;
  min-width: 0;
}
.brand-name {
  font-size: 15px;
  font-weight: 700;
  color: var(--mw-side-text);
  letter-spacing: 0.5px;
  white-space: nowrap;
}
.brand-fresh {
  font-size: 14px;
  font-weight: 800;
  color: var(--el-color-primary);
  letter-spacing: 1px;
  white-space: nowrap;
}
.side-nav {
  flex: 1;
  min-height: 0;
  overflow-y: auto;
  overflow-x: hidden;
  display: flex;
  flex-direction: column;
  gap: 2px;
  padding: 6px 10px;
}
.nav-link {
  display: flex;
  align-items: center;
  gap: 10px;
  color: var(--mw-side-text-2);
  text-decoration: none;
  font-size: 13px;
  line-height: 1;
  padding: 10px 12px;
  border-radius: 10px;
  white-space: nowrap;
  transition: background-color 0.15s ease, color 0.15s ease;
}
.nav-link:hover {
  color: var(--mw-side-text);
  background: var(--mw-card-soft);
}
.nav-link.active {
  color: #FFFFFF;
  font-weight: 600;
  background: var(--el-color-primary);
}
.side-ico {
  width: 16px;
  height: 16px;
  flex-shrink: 0;
  display: inline-flex;
  align-items: center;
  justify-content: center;
}
.side-user {
  margin: 10px;
  padding: 12px;
  background: var(--mw-card);
  border: 1px solid var(--mw-border);
  border-radius: 12px;
  display: flex;
  align-items: center;
  gap: 10px;
  flex-shrink: 0;
}
.side-avatar {
  width: 34px;
  height: 34px;
  border-radius: 50%;
  background: var(--mw-card-soft);
  border: 1px solid var(--mw-border);
  color: var(--mw-side-text);
  font-size: 14px;
  font-weight: 700;
  display: flex;
  align-items: center;
  justify-content: center;
  flex-shrink: 0;
}
.side-user-meta {
  flex: 1;
  min-width: 0;
}
.side-user-name {
  display: block;
  font-size: 12px;
  color: var(--mw-side-text-2);
  white-space: nowrap;
  overflow: hidden;
  text-overflow: ellipsis;
}
.side-user .el-button {
  flex-shrink: 0;
}
.side-collapsed {
  width: 64px;
}
.side-collapsed .side-label,
.side-collapsed .side-brand {
  justify-content: center;
  padding-left: 0;
  padding-right: 0;
}
.side-collapsed .nav-link {
  justify-content: center;
  padding-left: 0;
  padding-right: 0;
}
.side-collapsed .side-user {
  flex-direction: column;
  align-items: center;
  padding: 8px 4px;
}
.side-collapsed .side-user .el-button {
  width: 100%;
  padding: 5px 0;
  font-size: 11px;
}
.console-main {
  flex: 1;
  min-width: 0;
  display: flex;
  flex-direction: column;
  height: 100vh;
}
.console-topbar {
  height: 60px;
  flex-shrink: 0;
  display: flex;
  align-items: center;
  gap: 12px;
  padding: 0 20px;
  background: var(--mw-side-bg);
  border-bottom: 1px solid var(--mw-side-border);
}
.side-toggle {
  width: 32px;
  height: 32px;
  border-radius: 8px;
  border: 1px solid var(--mw-border);
  background: var(--mw-card);
  color: var(--mw-side-text-2);
  display: inline-flex;
  align-items: center;
  justify-content: center;
  cursor: pointer;
}
.side-toggle:hover {
  color: var(--mw-side-text);
  background: var(--mw-card-soft);
}
.theme-toggle {
  padding: 7px 9px;
  display: inline-flex;
  align-items: center;
}
.topbar-capsules {
  margin-left: auto;
  display: flex;
  align-items: center;
  gap: 8px;
}
.console-topbar .tag-merchant.el-tag {
  --el-tag-bg-color: var(--mw-ok-bg);
  --el-tag-border-color: var(--mw-ok-border);
  --el-tag-text-color: var(--mw-ok-text);
  border-radius: 999px;
}
.console-content {
  flex: 1;
  min-height: 0;
  overflow-y: auto;
  padding: 20px;
  background: var(--mw-bg);
}
/* P12-3 登录页无壳：内容区去掉内边距，分屏拉满全高（front-admin 同款抵消手法） */
.content-full {
  padding: 0;
}
/* ---- 通用页样式（各页共用） ---- */
.page {
  max-width: 1280px;
  margin: 0 auto;
}
.page-title {
  font-size: 20px;
  font-weight: 700;
  color: var(--el-text-color-primary);
  margin: 0 0 4px;
  letter-spacing: 0.2px;
}
.page-head {
  display: flex;
  align-items: center;
  gap: 10px;
}
.page-note {
  font-size: 12px;
  color: var(--el-text-color-secondary);
  line-height: 1.7;
}
.el-table {
  border-radius: 14px;
  overflow: hidden;
  font-variant-numeric: tabular-nums;
}
.el-button {
  border-radius: 10px;
}
.el-dialog,
.el-message-box {
  border-radius: 14px;
}
.state-box {
  padding: 40px;
  text-align: center;
  background: var(--mw-card);
  border: 1px solid var(--mw-border);
  border-radius: 14px;
}
.state-title {
  font-size: 15px;
  font-weight: 600;
  margin-bottom: 6px;
  color: var(--el-text-color-primary);
}
.state-desc {
  font-size: 13px;
  color: var(--el-text-color-secondary);
}
.mw-confirm {
  width: 560px;
  max-width: 92vw;
}
.mw-confirm .el-message-box__message {
  white-space: pre-line;
  line-height: 1.75;
  font-size: 13px;
  color: var(--el-text-color-regular);
}
/* ---- 滚动条（随主题变量） ---- */
* {
  scrollbar-width: thin;
  scrollbar-color: var(--mw-scroll-thumb) transparent;
}
::-webkit-scrollbar {
  width: 6px;
  height: 6px;
}
::-webkit-scrollbar-track {
  background: transparent;
}
::-webkit-scrollbar-thumb {
  background: var(--mw-scroll-thumb);
  border-radius: 3px;
}
::-webkit-scrollbar-thumb:hover {
  background: var(--mw-scroll-thumb-hover);
}
::-webkit-scrollbar-corner {
  background: transparent;
}
</style>

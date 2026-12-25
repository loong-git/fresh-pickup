// P12-3 商家网页版路由：本批仅登录页 + 工作台首页
// 单向依赖 router → api；api 层 401 跳转通过注册回调实现
import { createRouter, createWebHistory } from 'vue-router'
import { getStoredToken, setUnauthorizedHandler } from '../api'

const routes = [
  { path: '/', redirect: '/workspace' },
  {
    path: '/login',
    name: 'login',
    component: () => import('../views/Login.vue'),
    meta: { requiresAuth: false }
  },
  {
    path: '/workspace',
    name: 'workspace',
    component: () => import('../views/Workspace.vue'),
    meta: { requiresAuth: true }
  },
  // 未知路径统一回工作台（登录守卫会拦未登录用户）
  { path: '/:pathMatch(.*)*', redirect: '/workspace' }
]

const router = createRouter({
  history: createWebHistory(),
  routes
})

// 全局前置守卫：无 token 且非 /login → 跳登录；有 token 且访问 /login → 回工作台
router.beforeEach((to) => {
  const hasToken = !!getStoredToken()
  if (!hasToken && to.path !== '/login') {
    return { path: '/login' }
  }
  if (hasToken && to.path === '/login') {
    return { path: '/workspace' }
  }
  return true
})

// 401 统一回登录页（replace 避免后退撞回 401）
setUnauthorizedHandler(() => {
  if (router.currentRoute.value.path !== '/login') {
    router.replace('/login')
  }
})

export default router

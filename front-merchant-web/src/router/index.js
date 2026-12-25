// P12-3 商家网页版路由：登录页 + 工作台 + 商品管理（列表 / 新增 / 编辑）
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
  // P12-3 第二批：商品管理列表 + 商品编辑/新增（P12-3 契约 §1 选「/dishes/new + /dishes/:id/edit」形态）
  {
    path: '/dishes',
    name: 'dishes',
    component: () => import('../views/Dishes.vue'),
    meta: { requiresAuth: true }
  },
  {
    path: '/dishes/new',
    name: 'dish-new',
    component: () => import('../views/DishEdit.vue'),
    meta: { requiresAuth: true }
  },
  {
    path: '/dishes/:id/edit',
    name: 'dish-edit',
    component: () => import('../views/DishEdit.vue'),
    meta: { requiresAuth: true }
  },
  // P12-3 第三批：备货单（只读）与供货明细（含缺货登记写侧）
  {
    path: '/pickup-plan',
    name: 'pickup-plan',
    component: () => import('../views/PickupPlan.vue'),
    meta: { requiresAuth: true }
  },
  {
    path: '/plan-orders',
    name: 'plan-orders',
    component: () => import('../views/PlanOrders.vue'),
    meta: { requiresAuth: true }
  },
  // P12-3 第四批：数据看板（只读）与营销参与态（只读，无报名口）
  {
    path: '/dashboard',
    name: 'dashboard',
    component: () => import('../views/Dashboard.vue'),
    meta: { requiresAuth: true }
  },
  {
    path: '/marketing',
    name: 'marketing',
    component: () => import('../views/Marketing.vue'),
    meta: { requiresAuth: true }
  },
  // P12-3 第五批：结算账单（只读）与评价管理（含回复）
  {
    path: '/settlements',
    name: 'settlements',
    component: () => import('../views/Settlements.vue'),
    meta: { requiresAuth: true }
  },
  {
    path: '/reviews',
    name: 'reviews',
    component: () => import('../views/Reviews.vue'),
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

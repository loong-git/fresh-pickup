// P12-3 商家网页版入口
// Element Plus 全量注册 + 中文 locale；主题挂载前先按 merchant_web_theme 挂 html.dark，
// 切换唯一入口 window.__setMerchantWebTheme（写档 + toggle class + 广播）。
import { createApp } from 'vue'
import ElementPlus from 'element-plus'
import 'element-plus/dist/index.css'
import 'element-plus/theme-chalk/dark/css-vars.css'
import zhCn from 'element-plus/es/locale/lang/zh-cn'
import App from './App.vue'
import router from './router'

const MERCHANT_WEB_THEME_KEY = 'merchant_web_theme'

// P12-3 禁止存储环境下读写守卫：读失败回落浅色档，写失败只丢主题记忆
let initialTheme = 'light'
try {
  initialTheme = localStorage.getItem(MERCHANT_WEB_THEME_KEY) === 'dark' ? 'dark' : 'light'
} catch (e) {
  // 禁存储环境按默认浅色档渲染
}
document.documentElement.classList.toggle('dark', initialTheme === 'dark')

window.__setMerchantWebTheme = (theme) => {
  const next = theme === 'dark' ? 'dark' : 'light'
  try {
    localStorage.setItem(MERCHANT_WEB_THEME_KEY, next)
  } catch (e) {
    // 落盘失败不影响本会话切换
  }
  document.documentElement.classList.toggle('dark', next === 'dark')
  window.dispatchEvent(new CustomEvent('merchant-web-theme-change', { detail: next }))
  return next
}

const app = createApp(App)
app.use(ElementPlus, { locale: zhCn })
app.use(router)
app.mount('#app')

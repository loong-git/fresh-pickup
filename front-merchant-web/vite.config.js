// P12-3 商家网页版 Vite 配置（照 front-admin/vite.config.js 同构）
// 端口钉死 5178 + strictPort：商家网页版 origin 必须与 CORS 白名单逐字一致，
// 顺延到未登记端口会被后端 CORS 拦成「网络异常」。
// 刻意不配 server.proxy：直连 BASE_URL（见 src/api/index.js），避免基址出现第二处真值。
import { defineConfig } from 'vite'
import vue from '@vitejs/plugin-vue'

export default defineConfig({
  plugins: [vue()],
  server: {
    port: 5178,
    strictPort: true
  },
  build: {
    rollupOptions: {
      output: {
        // P12-3 分包同构照运营端：Element Plus 独立 chunk，其余框架依赖进 vendor
        manualChunks(id) {
          if (!/[\\/]node_modules[\\/]/.test(id)) return undefined
          if (/[\\/]node_modules[\\/](element-plus|@element-plus)[\\/]/.test(id)) {
            return 'element-plus'
          }
          return 'vendor'
        }
      }
    }
  }
})

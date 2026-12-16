import react from '@vitejs/plugin-react'
import { defineConfig } from 'vite'

export default defineConfig({
  plugins: [react()],
  server: {
    strictPort: true,
    watch: { usePolling: true, interval: 300 },
    proxy: {
      '/api': { target: 'http://api:3000', changeOrigin: false },
    },
  },
})

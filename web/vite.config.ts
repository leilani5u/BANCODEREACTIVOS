import react from '@vitejs/plugin-react'
import { defineConfig } from 'vite'

// En desarrollo, /api y /health se reenvían a la API (perfil http de launchSettings) para que
// el navegador vea un solo origen y la cookie SameSite=Strict funcione igual que en producción.
export default defineConfig({
  plugins: [react()],
  server: {
    proxy: {
      '/api': 'http://localhost:5235',
      '/health': 'http://localhost:5235',
    },
  },
  build: {
    outDir: '../src/BancoReactivos.Api/wwwroot',
    emptyOutDir: true,
  },
})

import { defineConfig } from 'vite';
import react from '@vitejs/plugin-react';
import zaloMiniApp from 'zmp-vite-plugin';

export default defineConfig(({ mode }) => ({
  plugins: [react(), ...(mode === 'zalo' ? [zaloMiniApp()] : [])],
  server: {
    port: 5173,
    strictPort: true,
    proxy: {
      '/api': {
        target: process.env.VITE_KONNI_API_URL || 'http://localhost:4000',
        changeOrigin: true,
      },
    },
  },
  build: { outDir: mode === 'zalo' ? 'www' : 'dist', target: 'es2020' },
}));

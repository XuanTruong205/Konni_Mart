import { defineConfig, loadEnv } from 'vite';
import { resolve } from 'node:path';
import react from '@vitejs/plugin-react';
import zaloMiniApp from 'zmp-vite-plugin';

export default defineConfig(({ mode }) => {
  const env = loadEnv(mode, process.cwd(), '');
  if (mode === 'zalo' && (!env.VITE_ZALO_APP_ID || !env.VITE_API_URL?.startsWith('https://'))) {
    throw new Error('Cần VITE_ZALO_APP_ID và VITE_API_URL HTTPS trước khi build:zalo.');
  }
  const adminOnly = mode === 'admin' || env.VITE_ADMIN_ONLY === '1';
  const apiProxyTarget = env.API_PROXY_TARGET || 'http://127.0.0.1:3001';
  return {
    plugins: [react(), ...(mode === 'zalo' ? [zaloMiniApp()] : [])],
    resolve: {
      alias: {
        '@app-root': resolve(process.cwd(), adminOnly ? 'src/AdminRoot.tsx' : 'src/App.tsx'),
      },
    },
    server: {
      port: 5173,
      strictPort: true,
      proxy: { '/api': { target: apiProxyTarget, changeOrigin: true, secure: true } },
    },
    build: { outDir: mode === 'zalo' ? 'www' : 'dist', target: 'es2020' },
  };
});

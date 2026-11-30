import { defineConfig, loadEnv } from 'vite';
import react from '@vitejs/plugin-react';
import zaloMiniApp from 'zmp-vite-plugin';

export default defineConfig(({ mode }) => {
  const env = loadEnv(mode, process.cwd(), '');
  if (mode === 'zalo' && (!env.VITE_ZALO_APP_ID || !env.VITE_API_URL?.startsWith('https://'))) {
    throw new Error('Cần VITE_ZALO_APP_ID và VITE_API_URL HTTPS trước khi build:zalo.');
  }
  return {
    plugins: [react(), ...(mode === 'zalo' ? [zaloMiniApp()] : [])],
    server: {
      port: 5173,
      strictPort: true,
      proxy: { '/api': env.API_PROXY_TARGET || 'http://127.0.0.1:3001' },
      // Metro writes its own caches/assets; those must not reload the Storefront.
      watch: { ignored: ['**/expo-preview/**'] },
    },
    build: { outDir: mode === 'zalo' ? 'www' : 'dist', target: 'es2020' },
  };
});

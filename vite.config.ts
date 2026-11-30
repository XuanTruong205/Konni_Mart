import { defineConfig } from 'vite';
import react from '@vitejs/plugin-react';
import zaloMiniApp from 'zmp-vite-plugin';
export default defineConfig(({mode})=>({
  plugins:[react(),...(mode==='zalo'?[zaloMiniApp()]:[])],
  server:{port:5173,strictPort:true},
  build:{outDir:mode==='zalo'?'www':'dist',target:'es2020'}
}));

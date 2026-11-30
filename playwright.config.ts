import {defineConfig} from '@playwright/test';
export default defineConfig({
  testDir:'./tests',testMatch:['**/product-detail.spec.ts','**/search.spec.ts','**/toast-layer.spec.ts','**/local-checkout.spec.ts'],workers:1,use:{baseURL:'http://127.0.0.1:5180'},
  webServer:{command:'npx vite --host 127.0.0.1 --port 5180',url:'http://127.0.0.1:5180'}
});

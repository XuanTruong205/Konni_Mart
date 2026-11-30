import { defineConfig } from '@playwright/test';
export default defineConfig({
  testDir: './tests',
  workers: 1,
  use: { baseURL: 'http://127.0.0.1:5180', headless: true, trace: 'retain-on-failure' },
  webServer: [
    { command: 'node scripts/e2e-server.mjs', url: 'http://127.0.0.1:3002/api/health', reuseExistingServer: false },
    { command: 'npx vite --host 127.0.0.1 --port 5180', url: 'http://127.0.0.1:5180', env: { API_PROXY_TARGET: 'http://127.0.0.1:3002' }, reuseExistingServer: false },
  ],
});

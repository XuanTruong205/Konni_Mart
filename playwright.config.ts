import { defineConfig } from '@playwright/test';

export default defineConfig({
  testDir: './tests',
  testMatch: [
    '**/product-detail.spec.ts',
    '**/search.spec.ts',
    '**/toast-layer.spec.ts',
    '**/live-contract.spec.ts',
    '**/supabase-live-e2e.spec.ts',
  ],
  workers: 1,
  use: { baseURL: 'http://127.0.0.1:5180' },
  webServer: [
    {
      command: 'node ../Konni_Mart_Admin/server/index.mjs',
      url: 'http://127.0.0.1:4100/api/v1/system/health',
      env: { PORT: '4100' },
    },
    {
      command: 'npx vite --host 127.0.0.1 --port 5180',
      url: 'http://127.0.0.1:5180',
      env: { VITE_KONNI_API_URL: 'http://127.0.0.1:4100' },
    },
  ],
});

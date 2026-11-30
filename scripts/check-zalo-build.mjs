import { build } from 'vite';
import { readFileSync, existsSync } from 'node:fs';
import assert from 'node:assert/strict';

// Packaging smoke test only. These deliberately unusable values are never a release config.
process.env.VITE_ZALO_APP_ID = '0000000000000000000';
process.env.VITE_API_URL = 'https://example.invalid';
const outDir = 'test-results/zalo-smoke';
await build({ mode: 'zalo', build: { outDir } });
const config = JSON.parse(readFileSync(`${outDir}/app-config.json`, 'utf8'));
assert.ok(config.listSyncJS.length > 0);
assert.ok(config.listCSS.length > 0);
for (const path of [...config.listSyncJS, ...config.listCSS]) assert.ok(existsSync(`${outDir}/${path}`), `Missing ${path}`);
console.log('Zalo packaging smoke test passed. Test-only artifacts; not configured for deployment.');

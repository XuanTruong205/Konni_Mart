import express from 'express';
import { existsSync } from 'node:fs';
import { resolve } from 'node:path';
import { openDatabase, resolveDatabaseTarget } from './db.mjs';
import { createApp } from './app.mjs';

if (process.env.NODE_ENV === 'production' && !process.env.ALLOWED_ORIGINS) {
  throw new Error('Production yêu cầu cấu hình ALLOWED_ORIGINS.');
}
const db = await openDatabase(resolveDatabaseTarget());
const app = createApp({
  db,
  origins: process.env.ALLOWED_ORIGINS?.split(',').map(s => s.trim()),
  deliveryAreas: process.env.DELIVERY_AREAS?.split('|').map(s => s.trim()).filter(Boolean),
  supportPhone: process.env.SUPPORT_PHONE || '',
  deliveryEnabled: process.env.DELIVERY_V1_ENABLED === 'true',
});
if (existsSync(resolve('dist/index.html'))) {
  app.use(express.static(resolve('dist')));
  app.get('/{*path}', (_req, res) => res.sendFile(resolve('dist/index.html')));
}
const server = app.listen(Number(process.env.PORT || 3001), '127.0.0.1', () => console.log(`Vườn Nhà API: http://127.0.0.1:${process.env.PORT || 3001}`));
for (const signal of ['SIGTERM', 'SIGINT']) process.on(signal, () => server.close(async () => { await db.close(); process.exit(0); }));

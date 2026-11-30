import express from 'express';
import { existsSync } from 'node:fs';
import { resolve } from 'node:path';
import { openDatabase } from './db.mjs';
import { createApp } from './app.mjs';
import {runtimeConfig} from './runtime-config.mjs';

if (process.env.NODE_ENV === 'production' && !process.env.ALLOWED_ORIGINS) {
  throw new Error('Production yêu cầu cấu hình ALLOWED_ORIGINS.');
}
const runtime=runtimeConfig();
const db = openDatabase(process.env.KONNI_DATABASE_PATH||runtime.databasePath||process.env.DATABASE_PATH);
const app = createApp({ db, careStage: /^[1-3]$/.test(process.env.ORDER_CARE_STAGE || '') ? Number(process.env.ORDER_CARE_STAGE) : 0, origins: process.env.ALLOWED_ORIGINS?.split(',').map(s => s.trim()), deliveryAreas: process.env.DELIVERY_AREAS?.split('|').map(s => s.trim()).filter(Boolean), supportPhone: process.env.SUPPORT_PHONE || '', deliveryEnabled: process.env.DELIVERY_V1_ENABLED === 'true' });
if (existsSync(resolve('dist/index.html'))) {
  app.use(express.static(resolve('dist')));
  app.get('/{*path}', (_req, res) => res.sendFile(resolve('dist/index.html')));
}
const port=Number(process.env.PORT||3001);
const server = app.listen(port, '127.0.0.1', () => console.log(`KONNI MART API: http://127.0.0.1:${port}`));
const alias=runtime.compatPort&&runtime.compatPort!==port?app.listen(runtime.compatPort,'127.0.0.1',()=>console.log(`KONNI MART compatible API: http://127.0.0.1:${runtime.compatPort}`)):null;
for (const signal of ['SIGTERM','SIGINT'])process.on(signal,()=>{const servers=[server,...(alias?[alias]:[])];let left=servers.length;for(const item of servers)item.close(()=>{if(!--left){db.close();process.exit(0);}});});

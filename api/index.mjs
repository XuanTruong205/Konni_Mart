import { openDatabase } from '../server/db.mjs';
import { setAdmin } from '../server/admin-auth.mjs';
import { createApp } from '../server/app.mjs';

let appPromise = null;

function buildAllowedOrigins() {
  const list = new Set(['http://localhost:5173', 'http://127.0.0.1:5173', 'http://localhost:5174', 'http://127.0.0.1:5174']);
  for (const envUrl of [process.env.VERCEL_URL, process.env.VERCEL_BRANCH_URL, process.env.VERCEL_PROJECT_PRODUCTION_URL]) {
    if (envUrl) list.add(envUrl.startsWith('http') ? envUrl : `https://${envUrl}`);
  }
  if (process.env.ALLOWED_ORIGINS) {
    for (const o of process.env.ALLOWED_ORIGINS.split(',').map(s => s.trim()).filter(Boolean)) {
      list.add(o);
    }
  }
  return [...list];
}

async function getApp() {
  if (!appPromise) {
    appPromise = (async () => {
      const dbPath = process.env.DATABASE_PATH || '/tmp/konni-mart.sqlite';
      const db = openDatabase(dbPath);
      const countRow = db.prepare('SELECT COUNT(*) AS count FROM admin_users').get();
      if (!countRow || countRow.count === 0) {
        const email = process.env.ADMIN_EMAIL || 'admin@gmail.com';
        const password = process.env.ADMIN_PASSWORD || '123456';
        const name = process.env.ADMIN_NAME || 'Chủ cửa hàng';
        await setAdmin(db, email, password, { name, role: 'owner' });
      }
      return createApp({
        db,
        origins: buildAllowedOrigins(),
        trustProxy: true,
        deliveryAreas: process.env.DELIVERY_AREAS?.split('|').map(s => s.trim()).filter(Boolean) || [],
        supportPhone: process.env.SUPPORT_PHONE || '',
      });
    })();
  }
  return appPromise;
}

export default async function handler(req, res) {
  if (req.url && !req.url.startsWith('/api')) {
    req.url = `/api${req.url.startsWith('/') ? '' : '/'}${req.url}`;
  }
  const app = await getApp();
  return app(req, res);
}

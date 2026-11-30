import { openDatabase, resolveDatabaseTarget } from '../server/db.mjs';
import { setAdmin } from '../server/admin-auth.mjs';
import { createApp } from '../server/app.mjs';

let appPromise = null;

function buildAllowedOrigins() {
  const list = [
    /^http:\/\/(localhost|127\.0\.0\.1)(:\d+)?$/i,
    /^http:\/\/(192\.168\.\d+\.\d+|10\.\d+\.\d+\.\d+|172\.(1[6-9]|2\d|3[01])\.\d+\.\d+)(:\d+)?$/i,
    /^https:\/\/([a-z0-9-]+\.)?(zdn\.vn|zalo\.me|zaloapp\.com)$/i,
    /^zbrowser:\/\//i,
  ];
  for (const envUrl of [process.env.VERCEL_URL, process.env.VERCEL_BRANCH_URL, process.env.VERCEL_PROJECT_PRODUCTION_URL]) {
    if (envUrl) list.push(envUrl.startsWith('http') ? envUrl : `https://${envUrl}`);
  }
  if (process.env.ALLOWED_ORIGINS) {
    for (const o of process.env.ALLOWED_ORIGINS.split(',').map(s => s.trim()).filter(Boolean)) {
      list.push(o);
    }
  }
  return list;
}

async function getApp() {
  if (!appPromise) {
    appPromise = (async () => {
      const dbTarget = resolveDatabaseTarget(process.env, '/tmp/konni-mart.sqlite');
      const db = await openDatabase(dbTarget);
      const countRow = await db.get('SELECT COUNT(*) AS count FROM admin_users');
      if (!countRow || Number(countRow.count) === 0) {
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
        deliveryEnabled: process.env.DELIVERY_V1_ENABLED === 'true',
      });
    })().catch((err) => {
      appPromise = null;
      throw err;
    });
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

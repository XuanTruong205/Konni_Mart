import { createApp } from '../server/app.mjs';
import { createPool } from '../server/db.mjs';

const readRoutes = /^(?:system\/health|loyalty\/me|products\/(?:suggest|[a-z0-9_-]+\/reviews)|policies|delivery\/(?:areas|slots)|orders(?:\/KM[0-9-]+(?:\/support)?)?|order-requests\/[a-zA-Z0-9_-]+)$/;
const writeRoutes = /^(?:sessions\/(?:bootstrap|claim-guest-orders)|auth\/zalo-verify|checkout\/quote|delivery\/verify-address|orders\/lookup-verify|orders(?:\/KM[0-9-]+\/(?:cancel|rebuy-preview|tickets|returns|reviews|confirmations\/[a-zA-Z0-9_-]+\/respond))?)$/;
let app;

export default function storefront(req, res) {
  const url = new URL(req.url, 'http://localhost');
  const routes = url.searchParams.getAll('storeRoute');
  const route = routes[0] ?? '';
  const readable = readRoutes.test(route);
  const writable = writeRoutes.test(route);
  const allowed = req.method === 'GET' ? readable
    : req.method === 'POST' ? writable
    : req.method === 'OPTIONS' && (readable || writable);
  if (routes.length !== 1 || !allowed) return res.status(404).end();
  if (!process.env.DATABASE_URL) {
    return res.status(503).json({ error: {
      code: 'STOREFRONT_UNAVAILABLE',
      message: 'Cửa hàng chưa sẵn sàng nhận yêu cầu.',
    } });
  }
  url.searchParams.delete('storeRoute');
  req.url = '/api/v1/' + route + url.search;
  res.setHeader('Cache-Control', 'no-store');
  app ??= createApp(createPool());
  return app(req, res);
}

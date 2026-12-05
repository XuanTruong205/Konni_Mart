import { createApp } from '../server/app.mjs';
import { createPool } from '../server/db.mjs';

const validAdminRoute = /^(?:[a-z-]+(?:\/[a-z-]+)*|oms\/orders\/KM\d{6}-\d+(?:\/(?:reveal-phone|weigh-item|handle-cancel-request|delivery-failed))?|orders\/KM\d{6}-\d+\/(?:detail|claim|start-picking|propose-confirmation|pack|dispatch|complete|cancel)|products\/[a-z0-9_-]+\/branch-update|tickets\/[A-Za-z0-9_-]+\/status|returns\/[A-Za-z0-9_-]+\/review|refunds\/[0-9a-fA-F-]+\/execute|reviews\/[0-9a-fA-F-]+\/moderate)$/;

let app;
export default function admin(req, res) {
  const url = new URL(req.url, 'http://localhost');
  const route = url.searchParams.get('adminRoute') ?? '';
  if (!validAdminRoute.test(route)) return res.status(404).end();
  url.searchParams.delete('adminRoute');
  req.url = '/api/v1/admin/' + route + '?' + url.searchParams.toString();
  app ??= createApp(createPool());
  return app(req, res);
}

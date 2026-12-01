import {createApp} from '../server/app.mjs';
import {createPool} from '../server/db.mjs';
let app;
export default function admin(req,res) {
  const url = new URL(req.url,'http://localhost');
  const route = url.searchParams.get('adminRoute') ?? '';
  if (!/^[a-z-]+(?:\/[a-z-]+)*$/.test(route) && !/^orders\/KM\d{6}-\d+\/claim$/.test(route)) return res.status(404).end();
  url.searchParams.delete('adminRoute');
  req.url = '/api/v1/admin/'+route+'?'+url.searchParams.toString();
  app ??= createApp(createPool());
  return app(req,res);
}

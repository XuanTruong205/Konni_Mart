import {createApp} from '../server/app.mjs';
import {createPool} from '../server/db.mjs';
let app;
export default function catalog(req,res) {
  if (!['GET','OPTIONS'].includes(req.method)) return res.status(405).end();
  if (!process.env.DATABASE_URL) return res.status(503).json({error:'CATALOG_UNAVAILABLE'});
  app ??= createApp(createPool());
  const url = new URL(req.url,'http://localhost');
  req.url = '/api/v1/catalog' + url.search;
  return app(req,res);
}

import { createServer } from 'node:http';
import { createHash } from 'node:crypto';
import { createReadStream, readFileSync, realpathSync, statSync } from 'node:fs';
import path from 'node:path';

// Rebuild Flutter, then restart only this server. Keep Metro and its tunnel
// running so an already scanned Expo Go session can reload the latest UI.
const build = realpathSync(process.env.KONNI_PREVIEW_BUILD || process.argv[2] || 'flutter_app/build/web');
const revision = createHash('sha256').update(readFileSync(path.join(build, 'main.dart.js'))).digest('hex').slice(0, 12);
const current = '/preview/' + revision + '/';
const types = {
  '.html': 'text/html; charset=utf-8', '.js': 'application/javascript; charset=utf-8',
  '.json': 'application/json; charset=utf-8', '.wasm': 'application/wasm',
  '.css': 'text/css', '.png': 'image/png', '.jpg': 'image/jpeg', '.jpeg': 'image/jpeg',
  '.svg': 'image/svg+xml', '.webp': 'image/webp', '.ico': 'image/x-icon',
  '.ttf': 'font/ttf', '.otf': 'font/otf', '.woff2': 'font/woff2',
};

createServer((request, response) => {
  response.setHeader('Cache-Control', 'no-store');
  response.setHeader('X-Content-Type-Options', 'nosniff');
  response.setHeader('X-Konni-Preview-Version', revision);
  if (!['GET', 'HEAD'].includes(request.method)) return response.writeHead(405).end();
  let pathname;
  try { pathname = decodeURIComponent(new URL(request.url, 'http://localhost').pathname); }
  catch { return response.writeHead(400).end(); }
  if (pathname === '/preview.json') {
    response.setHeader('Content-Type', types['.json']);
    return response.end(request.method === 'HEAD' ? undefined : JSON.stringify({version: revision, path: current}));
  }
  const legacy = '/storefront/';
  const oldEntry = /^\/preview\/[a-f0-9]{12}\/(index\.html)?$/.test(pathname) &&
    pathname !== current && pathname !== current + 'index.html';
  if (oldEntry || pathname === legacy || pathname === legacy + 'index.html') {
    return response.writeHead(307, {Location: current}).end();
  }
  const prefix = pathname.startsWith(current) ? current : legacy;
  if (!pathname.startsWith(prefix)) return response.writeHead(404).end();
  const resource = pathname.slice(prefix.length) || 'index.html';
  try {
    const filename = realpathSync(path.join(build, resource));
    const relative = path.relative(build, filename);
    if (relative.startsWith('..') || path.isAbsolute(relative) || !statSync(filename).isFile()) {
      return response.writeHead(404).end();
    }
    response.setHeader('Content-Type', types[path.extname(filename)] || 'application/octet-stream');
    if (request.method === 'HEAD') return response.end();
    if (resource === 'index.html') {
      return response.end(readFileSync(filename, 'utf8').replace(/<base href="[^"]*">/, '<base href="' + current + '">'));
    }
    if (resource === 'flutter_bootstrap.js') {
      return response.end(readFileSync(filename, 'utf8').replace(/_flutter\.loader\.load\(\{[\s\S]*?\}\);?\s*$/, '_flutter.loader.load();'));
    }
    // Old service workers unregister without deleting localStorage or buyer sessions.
    if (resource === 'flutter_service_worker.js') {
      return response.end("self.addEventListener('install',()=>self.skipWaiting());self.addEventListener('activate',()=>self.registration.unregister());");
    }
    const stream = createReadStream(filename);
    stream.on('error', () => response.destroy());
    stream.pipe(response);
  } catch { response.writeHead(404).end(); }
}).listen(Number(process.env.KONNI_PREVIEW_PORT || 4189), '127.0.0.1', () => {
  console.log('Flutter preview ready ' + current);
});

import { readFile, realpath, stat } from 'node:fs/promises';
import path from 'node:path';
import { createHash } from 'node:crypto';
import { promisify } from 'node:util';
import { gzip } from 'node:zlib';

const compress = promisify(gzip);
const supported = /^(?:index\.html|flutter(?:_bootstrap)?\.js|main\.dart\.js|canvaskit\/(?:[a-z_]+\/)?[a-z_]+\.(?:js|wasm))$/;

/** Static build files only. Never install this middleware on API routes. */
export function createPreviewAssetsMiddleware(directory) {
  const root = path.resolve(directory);
  const cache = new Map();
  return async function previewAssets(req, res, next) {
    if (!['GET', 'HEAD'].includes(req.method)) return next();
    let relative;
    try { relative = decodeURIComponent((req.path || req.url).split('?')[0]).replace(/^\/+/, '') || 'index.html'; }
    catch { return next(); }
    if (!supported.test(relative)) return next();
    const filename = path.resolve(root, relative);
    if (!filename.startsWith(root + path.sep)) return next();
    try {
      const resolved = await realpath(filename);
      if (!resolved.startsWith(root + path.sep)) return next();
      const info = await stat(resolved);
      if (!info.isFile()) return next();
      const version = `${info.size}:${info.mtimeMs}`;
      let entry = cache.get(filename);
      if (!entry || entry.version !== version) {
        const raw = await readFile(resolved);
        const zipped = await compress(raw);
        entry = { version, raw, zipped, hash: createHash('sha256').update(raw).digest('hex') };
        if (cache.size >= 16) cache.delete(cache.keys().next().value);
        cache.set(filename, entry);
      }
      const accept = String(req.headers['accept-encoding'] || '');
      const gzipAccepted = accept.split(',').some(part => {
        const [encoding, ...params] = part.trim().split(';');
        return encoding.toLowerCase() === 'gzip' && !params.some(p => /^q\s*=\s*0(?:\.0*)?\s*$/.test(p.trim()));
      });
      const body = gzipAccepted ? entry.zipped : entry.raw;
      const etag = `"${entry.hash}-${gzipAccepted ? 'gzip' : 'identity'}"`;
      res.setHeader('Cache-Control', 'public, max-age=0, must-revalidate');
      res.removeHeader('Pragma'); res.removeHeader('Expires');
      res.setHeader('Vary', 'Accept-Encoding');
      res.setHeader('ETag', etag);
      res.setHeader('Content-Type', relative.endsWith('.wasm') ? 'application/wasm' : relative.endsWith('.html') ? 'text/html; charset=utf-8' : 'text/javascript; charset=utf-8');
      if (String(req.headers['if-none-match'] || '').split(',').map(v=>v.trim().replace(/^W\//,'')).includes(etag)) {
        res.statusCode = 304; return res.end();
      }
      if (gzipAccepted) res.setHeader('Content-Encoding', 'gzip');
      res.setHeader('Content-Length', body.length);
      res.statusCode = 200;
      res.end(req.method === 'HEAD' ? undefined : body);
    } catch (error) {
      if (['ENOENT', 'ENOTDIR'].includes(error.code)) return next();
      next(error);
    }
  };
}

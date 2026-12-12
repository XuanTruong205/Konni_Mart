import test from 'node:test';
import assert from 'node:assert/strict';
import { mkdtemp, writeFile, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import path from 'node:path';
import http from 'node:http';
import { createPreviewAssetsMiddleware } from '../scripts/preview-assets.mjs';

test('preview gzip, warm 304 and build invalidation without caching APIs', async () => {
  const dir = await mkdtemp(path.join(tmpdir(), 'konni-preview-cache-'));
  const source = 'const product = "konni";\n'.repeat(20000);
  await writeFile(path.join(dir, 'main.dart.js'), source);
  await writeFile(path.join(dir, '.env'), 'private-test-only');
  const middleware = createPreviewAssetsMiddleware(dir);
  const server = http.createServer((req,res)=>middleware(req,res,()=>{res.statusCode=404;res.end();}));
  await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve));
  const base = `http://127.0.0.1:${server.address().port}`;
  try {
    const first = await fetch(base+'/main.dart.js', {headers:{'Accept-Encoding':'gzip'}});
    assert.equal(first.headers.get('content-encoding'),'gzip');
    assert(Number(first.headers.get('content-length')) < source.length / 4);
    assert.equal(await first.text(),source);
    const etag=first.headers.get('etag');
    const warm=await fetch(base+'/main.dart.js?reload=2',{headers:{'Accept-Encoding':'gzip','If-None-Match':etag}});
    assert.equal(warm.status,304);assert.equal((await warm.arrayBuffer()).byteLength,0);
    await writeFile(path.join(dir,'main.dart.js'),source+'\nconst changed=true;');
    const updated=await fetch(base+'/main.dart.js',{headers:{'Accept-Encoding':'gzip','If-None-Match':etag}});
    assert.equal(updated.status,200);assert.notEqual(updated.headers.get('etag'),etag);
    assert((await updated.text()).includes('changed=true'));
    const identity=await fetch(base+'/main.dart.js',{headers:{'Accept-Encoding':'gzip;q=0'}});
    assert.equal(identity.headers.get('content-encoding'),null);
    for(const resource of ['/api/v1/orders','/.env','/%2e%2e%2f.env']) {
      const response=await fetch(base+resource);assert.equal(response.status,404);assert.equal(response.headers.get('cache-control'),null);
    }
  } finally {server.closeAllConnections();await new Promise(resolve=>server.close(resolve));await rm(dir,{recursive:true,force:true});}
});

import test from 'node:test';
import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { createServer } from 'node:net';
import { mkdtemp, writeFile, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

test('Existing Expo URLs open latest Flutter without cache or service worker; static root stays contained', {timeout: 15000}, async () => {
  const build = await mkdtemp(path.join(tmpdir(), 'konni-preview-test-'));
  const port = await new Promise(resolve => {
    const socket = createServer();
    socket.listen(0, '127.0.0.1', () => {
      const value = socket.address().port;
      socket.close(() => resolve(value));
    });
  });
  await writeFile(path.join(build, 'main.dart.js'), 'window.konni = "new-build";');
  await writeFile(path.join(build, 'index.html'), '<base href="/storefront/"><script src="flutter_bootstrap.js"></script>');
  await writeFile(path.join(build, 'flutter_bootstrap.js'), '_flutter.loader.load({serviceWorkerSettings:{serviceWorkerVersion:"old"}});');
  await writeFile(path.join(build, 'flutter_service_worker.js'), 'old-worker');
  await writeFile(path.join(build, 'module.wasm'), 'wasm');
  const script = fileURLToPath(new URL('../scripts/serve-flutter-preview.mjs', import.meta.url));
  const child = spawn(process.execPath, [script, build], {
    env: {...process.env, KONNI_PREVIEW_BUILD: build, KONNI_PREVIEW_PORT: String(port)},
    stdio: ['ignore', 'pipe', 'pipe'], windowsHide: true,
  });
  const exited = new Promise(resolve => child.once('exit', resolve));
  try {
    await new Promise((resolve, reject) => {
      child.once('error', reject);
      child.once('exit', code => reject(new Error('Preview exited: ' + code)));
      child.stdout.on('data', chunk => { if (chunk.toString().includes('Flutter preview ready')) resolve(); });
      child.stderr.on('data', chunk => reject(new Error(chunk.toString())));
    });
    const origin = 'http://127.0.0.1:' + port;
    const info = await (await fetch(origin + '/preview.json')).json();
    assert.match(info.path, /^\/preview\/[a-f0-9]{12}\/$/);
    for (const entry of ['/storefront/', '/storefront/index.html', '/preview/000000000000/', '/preview/000000000000/index.html']) {
      const r = await fetch(origin + entry, {redirect: 'manual'});
      assert.equal(r.status, 307); assert.equal(r.headers.get('location'), info.path);
      assert.equal(r.headers.get('cache-control'), 'no-store');
    }
    const html = await (await fetch(origin + info.path)).text();
    assert(html.includes('<base href="' + info.path + '">'));
    const bootstrap = await (await fetch(origin + info.path + 'flutter_bootstrap.js')).text();
    assert.equal(bootstrap, '_flutter.loader.load();');
    const worker = await (await fetch(origin + info.path + 'flutter_service_worker.js')).text();
    assert(worker.includes('unregister()')); assert(!worker.includes('localStorage'));
    const head = await fetch(origin + info.path + 'main.dart.js', {method: 'HEAD'});
    assert.equal(head.status, 200); assert.equal(await head.text(), '');
    assert.match(head.headers.get('content-type'), /javascript/);
    assert.equal((await fetch(origin + info.path + 'module.wasm')).headers.get('content-type'), 'application/wasm');
    assert.equal((await fetch(origin + info.path, {method: 'POST'})).status, 405);
    assert.equal((await fetch(origin + info.path + 'missing.js')).status, 404);
    assert.equal((await fetch(origin + info.path + '..%5c..%5cpackage.json')).status, 404);
  } finally {
    child.kill(); await exited;
    const relative = path.relative(tmpdir(), build);
    assert(!relative.startsWith('..') && !path.isAbsolute(relative) && path.basename(build).startsWith('konni-preview-test-'));
    await rm(build, {recursive: true, force: true});
  }
});

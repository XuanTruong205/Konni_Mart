import { test, before, after } from 'node:test';
import assert from 'node:assert/strict';
import { once } from 'node:events';
import { createApp } from './app.mjs';
import { openDatabase } from './db.mjs';
import { setAdmin } from './admin-auth.mjs';
const db=openDatabase(':memory:');
const server=createApp({db,limits:false}).listen(0,'127.0.0.1');let url;
before(async()=>{await once(server,'listening');url=`http://127.0.0.1:${server.address().port}/api/admin`;await setAdmin(db,'admin@gmail.com','123456');});
after(async()=>{await new Promise(resolve=>server.close(resolve));db.close();});
async function login(email='admin@gmail.com',password='123456'){return fetch(`${url}/login`,{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({email,password})});}
test('password is hashed and wrong email/password cannot login',async()=>{
  const row=db.prepare('SELECT * FROM admin_users').get();assert.notEqual(row.password_hash,'123456');assert.equal(row.password_hash.length,128);assert.equal((await login('admin@gmail.com','wrong-password')).status,401);assert.equal((await login('other@gmail.com','123456')).status,401);assert.equal((await fetch(`${url}/orders`)).status,401);
});
test('login gives a bounded server session and logout revokes it',async()=>{
  const response=await login();assert.equal(response.status,200);const result=await response.json();assert.match(result.token,/^[a-f0-9]{64}$/);assert.ok(result.expiresAt>Date.now());assert.ok(result.expiresAt<=Date.now()+8*3600000);
  const headers={Authorization:`Bearer ${result.token}`};assert.equal((await fetch(`${url}/me`,{headers})).status,200);assert.equal((await fetch(`${url}/orders`,{headers})).status,200);assert.notEqual(db.prepare('SELECT token_hash FROM admin_sessions').get().token_hash,result.token);
  assert.equal((await fetch(`${url}/logout`,{method:'POST',headers})).status,200);assert.equal((await fetch(`${url}/orders`,{headers})).status,401);
});
test('expired sessions and old sessions after password reset are rejected',async()=>{
  const old=await (await login()).json();db.prepare('UPDATE admin_sessions SET expires_at = 0').run();assert.equal((await fetch(`${url}/orders`,{headers:{Authorization:`Bearer ${old.token}`}})).status,401);
  const active=await (await login()).json();await setAdmin(db,'admin@gmail.com','123456');assert.equal((await fetch(`${url}/orders`,{headers:{Authorization:`Bearer ${active.token}`}})).status,401);
});

test('stateless HMAC proof cookie restores valid session across fresh serverless DB when ADMIN_SESSION_SECRET is set', async () => {
  const prevSecret = process.env.ADMIN_SESSION_SECRET;
  process.env.ADMIN_SESSION_SECRET = 'test-serverless-secret-at-least-32-chars';
  const coldDb = openDatabase(':memory:');
  await setAdmin(coldDb, 'admin@gmail.com', '123456');
  const coldServer = createApp({ db: coldDb, limits: false }).listen(0, '127.0.0.1');
  try {
    const loginRes = await login();
    assert.equal(loginRes.status, 200);
    const cookieHeader = (loginRes.headers.get('set-cookie') || '').split(';')[0];
    assert.match(cookieHeader, /^km_admin_proof=/);
    const sessionData = await loginRes.json();

    await once(coldServer, 'listening');
    const coldUrl = `http://127.0.0.1:${coldServer.address().port}/api/admin`;

    // Without cookie on a fresh DB, bearer token alone fails:
    assert.equal((await fetch(`${coldUrl}/me`, { headers: { Authorization: `Bearer ${sessionData.token}` } })).status, 401);

    // With token-bound HttpOnly proof cookie, cold instance restores session cleanly:
    const restored = await fetch(`${coldUrl}/me`, {
      headers: { Authorization: `Bearer ${sessionData.token}`, Cookie: cookieHeader },
    });
    assert.equal(restored.status, 200);

    // Tampered token with wrong bearer hash is rejected even with valid cookie:
    assert.equal((await fetch(`${coldUrl}/me`, {
      headers: { Authorization: `Bearer ${'a'.repeat(64)}`, Cookie: cookieHeader },
    })).status, 401);

    // Explicit logout blocks reuse of proof cookie on the same DB:
    assert.equal((await fetch(`${coldUrl}/logout`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${sessionData.token}`, Cookie: cookieHeader },
    })).status, 200);
    assert.equal((await fetch(`${coldUrl}/me`, {
      headers: { Authorization: `Bearer ${sessionData.token}`, Cookie: cookieHeader },
    })).status, 401);
  } finally {
    await new Promise(resolve => coldServer.close(resolve));
    coldDb.close();
    if (prevSecret === undefined) delete process.env.ADMIN_SESSION_SECRET;
    else process.env.ADMIN_SESSION_SECRET = prevSecret;
  }
});

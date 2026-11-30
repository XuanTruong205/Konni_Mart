import { test, before, after } from 'node:test';
import assert from 'node:assert/strict';
import { once } from 'node:events';
import { createApp } from './app.mjs';
import { openDatabase, toPgSql, buildPgPoolConfig } from './db.mjs';
import { setAdmin } from './admin-auth.mjs';
const db = await openDatabase(':memory:');
const server = createApp({ db, limits: false }).listen(0, '127.0.0.1'); let url;
before(async()=>{if(!server.listening)await once(server,'listening');url=`http://127.0.0.1:${server.address().port}/api/admin`;await setAdmin(db,'admin@gmail.com','123456');});
after(async()=>{await new Promise(resolve=>server.close(resolve));await db.close();});
async function login(email='admin@gmail.com',password='123456'){return fetch(`${url}/login`,{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({email,password})});}
test('password is hashed and wrong email/password cannot login',async()=>{
  const row=await db.get('SELECT * FROM admin_users');assert.notEqual(row.password_hash,'123456');assert.equal(row.password_hash.length,128);assert.equal((await login('admin@gmail.com','wrong-password')).status,401);assert.equal((await login('other@gmail.com','123456')).status,401);assert.equal((await fetch(`${url}/orders`)).status,401);
});
test('login gives a bounded server session and logout revokes it',async()=>{
  const response=await login();assert.equal(response.status,200);const result=await response.json();assert.match(result.token,/^[a-f0-9]{64}$/);assert.ok(result.expiresAt>Date.now());assert.ok(result.expiresAt<=Date.now()+8*3600000);
  const headers={Authorization:`Bearer ${result.token}`};assert.equal((await fetch(`${url}/me`,{headers})).status,200);assert.equal((await fetch(`${url}/orders`,{headers})).status,200);assert.notEqual((await db.get('SELECT token_hash FROM admin_sessions')).token_hash,result.token);
  assert.equal((await fetch(`${url}/logout`,{method:'POST',headers})).status,200);assert.equal((await fetch(`${url}/orders`,{headers})).status,401);
});
test('expired sessions and old sessions after password reset are rejected',async()=>{
  const old=await (await login()).json();await db.run('UPDATE admin_sessions SET expires_at = 0');assert.equal((await fetch(`${url}/orders`,{headers:{Authorization:`Bearer ${old.token}`}})).status,401);
  const active=await (await login()).json();await setAdmin(db,'admin@gmail.com','123456');assert.equal((await fetch(`${url}/orders`,{headers:{Authorization:`Bearer ${active.token}`}})).status,401);
});

test('stateless HMAC proof cookie restores valid session across fresh serverless DB when ADMIN_SESSION_SECRET is set', async () => {
  const prevSecret = process.env.ADMIN_SESSION_SECRET;
  process.env.ADMIN_SESSION_SECRET = 'test-serverless-secret-at-least-32-chars';
  const coldDb = await openDatabase(':memory:');
  await setAdmin(coldDb, 'admin@gmail.com', '123456');
  const coldServer = createApp({ db: coldDb, limits: false }).listen(0, '127.0.0.1');
  try {
    if (!coldServer.listening) await once(coldServer, 'listening');
    const loginRes = await login();
    assert.equal(loginRes.status, 200);
    const cookieHeader = (loginRes.headers.get('set-cookie') || '').split(';')[0];
    assert.match(cookieHeader, /^km_admin_proof=/);
    const sessionData = await loginRes.json();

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
    coldServer.closeAllConnections?.();
    await new Promise(resolve => coldServer.close(resolve));
    await coldDb.close();
    if (prevSecret === undefined) delete process.env.ADMIN_SESSION_SECRET;
    else process.env.ADMIN_SESSION_SECRET = prevSecret;
  }
});

test('toPgSql translates SQL placeholders cleanly without modifying quoted literals', () => {
  assert.equal(
    toPgSql("SELECT 'what?''ok?' AS q, id FROM items WHERE a = ? AND b = ?"),
    "SELECT 'what?''ok?' AS q, id FROM items WHERE a = $1 AND b = $2",
  );
});

test('buildPgPoolConfig handles Supabase Transaction Pooler sslmode=require cleanly', () => {
  const cfg = buildPgPoolConfig('postgresql://postgres.ref:secret@aws-0-ap-northeast-1.pooler.supabase.com:6543/postgres?sslmode=require&pgbouncer=true');
  assert.equal(cfg.connectionString, 'postgresql://postgres.ref:secret@aws-0-ap-northeast-1.pooler.supabase.com:6543/postgres?pgbouncer=true');
  assert.deepEqual(cfg.ssl, { rejectUnauthorized: false });
  const localCfg = buildPgPoolConfig('postgresql://postgres:postgres@127.0.0.1:5432/postgres');
  assert.equal(localCfg.ssl, undefined);
});

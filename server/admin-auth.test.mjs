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

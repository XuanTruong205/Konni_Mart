import { isolatedTestDatabase } from './database-target.mjs';
import test from 'node:test';
import assert from 'node:assert/strict';
import { once } from 'node:events';
import { randomUUID, scryptSync } from 'node:crypto';
import { createPool } from '../server/db.mjs';
import { createApp } from '../server/app.mjs';

const isolatedDatabase = isolatedTestDatabase();
test('Staff authentication revokes stale sessions and records login/logout', {skip: !isolatedDatabase}, async t => {
  const pool = createPool(isolatedDatabase);
  t.after(() => pool.end());
  const id = randomUUID();
  const email = id + '@example.invalid';
  const password = randomUUID();
  const salt = randomUUID();
  const hash = ['scrypt', salt, scryptSync(password, salt, 64).toString('hex')].join('$');
  const server = createApp(pool).listen(0, '127.0.0.1');
  await once(server, 'listening');
  try {
    await pool.query('INSERT INTO public.staff_users (id,email,full_name,password_hash) VALUES ($1,$2,$3,$4)', [id,email,'Integration test',hash]);
    const url = 'http://127.0.0.1:' + server.address().port + '/api/v1/admin';
    const login = () => fetch(url + '/auth/login', {method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({email,password})});
    const access = async () => {
      const res = await login();
      assert.equal(res.status,200);
      return {Authorization:'Bearer ' + (await res.json()).token};
    };
    const first = await access();
    await pool.query('INSERT INTO public.staff_branch_roles(staff_id,branch_id,role) VALUES ($1,$2,$3)',[id,'konni-main','branch_manager']);
    const overview = await fetch(url+'/overview?branch_id=konni-main&days=7',{headers:first});
    assert.equal(overview.status,200);
    const snapshot = await overview.json();
    assert.equal(snapshot.daily.length,7);
    assert.ok(snapshot.daily.every(day=>Number.isFinite(day.value)));
    assert.equal((await fetch(url+'/overview?branch_id=outside-scope',{headers:first})).status,403);
    for (const resource of ['customers','batches','documents','suppliers','payments','refunds','reviews','logs','orders','shipments','tickets','staff','cms','promotions','reconciliations']) {
      const path=url+'/'+resource+'?branch_id=';
      assert.equal((await fetch(path+'konni-main')).status,401);
      assert.equal((await fetch(path+'outside-scope',{headers:first})).status,403);
      const list=await fetch(path+'konni-main',{headers:first});
      assert.equal(list.status,200,resource);
      assert.ok(Array.isArray((await list.json()).items));
    }
    await pool.query('DELETE FROM public.staff_branch_roles WHERE staff_id=$1',[id]);
    const search = branch_id => fetch(url + '/customers/search-by-phone',{
      method:'POST',headers:{...first,'Content-Type':'application/json'},
      body:JSON.stringify({branch_id,phone:'+12025550198',reason:'Integration test'})
    });
    for (const role of ['owner','branch_manager','picker','warehouse','shipper','cskh','accountant','content_editor']) {
      await pool.query('INSERT INTO public.staff_branch_roles(staff_id,branch_id,role) VALUES ($1,$2,$3)',[id,'konni-main',role]);
      await pool.query('UPDATE public.staff_users SET can_search_customer_phone=false WHERE id=$1',[id]);
      assert.equal((await search('konni-main')).status,403,role);
      await pool.query('UPDATE public.staff_users SET can_search_customer_phone=true WHERE id=$1',[id]);
      assert.equal((await search('outside-scope')).status,403,role);
      const expected = ['owner','branch_manager','cskh'].includes(role) ? 200 : 403;
      assert.equal((await search('konni-main')).status,expected,role);
      await pool.query('DELETE FROM public.staff_branch_roles WHERE staff_id=$1',[id]);
    }
    assert.equal((await fetch(url+'/me',{headers:first})).status,200);
    await pool.query('UPDATE public.staff_users SET session_version=session_version+1 WHERE id=$1',[id]);
    assert.equal((await fetch(url+'/me',{headers:first})).status,401);
    const second = await access();
    assert.equal((await fetch(url+'/auth/logout',{method:'POST',headers:second})).status,204);
    assert.equal((await fetch(url+'/me',{headers:second})).status,401);
    const log = await pool.query('SELECT action FROM public.audit_logs WHERE actor_staff_id=$1 ORDER BY id',[id]);
    assert.deepEqual(log.rows.map(row=>row.action).filter(action=>action.startsWith('staff.')),['staff.login','staff.login','staff.logout']);
  } finally {
    await new Promise(resolve => server.close(resolve));
    await pool.query('DELETE FROM public.audit_logs WHERE actor_staff_id=$1',[id]);
    await pool.query('DELETE FROM public.staff_users WHERE id=$1',[id]);
  }
});





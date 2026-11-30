import {test} from 'node:test';
import assert from 'node:assert/strict';
import {mkdtemp,rm} from 'node:fs/promises';
import {tmpdir} from 'node:os';
import {join,resolve,dirname,basename} from 'node:path';
import {createHash} from 'node:crypto';
import {openDatabase} from './db.mjs';
import {unifyStore} from '../scripts/unify-store.mjs';
test('unification preserves primary CMS and legacy guest tokens without changing either source',async t=>{
  const directory=await mkdtemp(join(tmpdir(),'konni-unify-'));
  t.after(async()=>{assert.equal(dirname(resolve(directory)),resolve(tmpdir()));assert.ok(basename(directory).startsWith('konni-unify-'));await rm(directory,{recursive:true,force:true});});
  const primary=join(directory,'admin.sqlite'),secondary=join(directory,'legacy.sqlite'),output=join(directory,'unified.sqlite');let a=openDatabase(primary),b=openDatabase(secondary);
  a.prepare("UPDATE store_settings SET value=? WHERE key='cms'").run(JSON.stringify({heroTitle:'Nội dung Admin đã chỉnh'}));a.prepare("DELETE FROM promotions WHERE code='VUON10'").run();a.prepare("DELETE FROM categories WHERE id='drinks'").run();const hash=createHash('sha256').update('legacy-token').digest('hex');b.prepare('INSERT INTO sessions VALUES (?,?)').run(hash,Date.now());a.close();b.close();
  const result=await unifyStore({primary,secondary,output});assert.equal(result.importedSessions,1);const merged=openDatabase(output);assert.ok(merged.prepare('SELECT * FROM sessions WHERE token_hash=?').get(hash));assert.equal(merged.prepare("SELECT value FROM store_settings WHERE key='cms'").get().value,JSON.stringify({heroTitle:'Nội dung Admin đã chỉnh'}));assert.equal(merged.prepare("SELECT code FROM promotions WHERE code='VUON10'").get(),undefined);assert.equal(merged.prepare("SELECT id FROM categories WHERE id='drinks'").get(),undefined);merged.close();
  a=openDatabase(primary);assert.equal(a.prepare('SELECT COUNT(*) AS n FROM sessions').get().n,0);a.close();b=openDatabase(secondary);assert.equal(b.prepare("SELECT value FROM store_settings WHERE key='cms'").get().value.includes('Nội dung Admin đã chỉnh'),false);b.close();
  await assert.rejects(()=>unifyStore({primary,secondary,output}),/chưa tồn tại/);
});

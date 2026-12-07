import assert from 'node:assert/strict';
import {once} from 'node:events';
import fs from 'node:fs/promises';
import {createPool} from '../server/db.mjs';
import {createApp} from '../server/app.mjs';

// Read-only transaction enforced by PostgreSQL, including every HTTP handler.
// Never seed fixtures into the shared KONNI database from this tool.
const pool=createPool();let client,server;
try {
 client=await pool.connect();await client.query('BEGIN READ ONLY');
 await client.query("SET LOCAL statement_timeout='15s'");
 let tail=Promise.resolve();
 const query=(...args)=>{const pending=tail.then(()=>client.query(...args));tail=pending.catch(()=>{});return pending;};
 server=createApp({query}).listen(0,'127.0.0.1');
 if(!server.listening)await once(server,'listening');
 const base='http://127.0.0.1:'+server.address().port+'/api/v1';
 const evidence={checkedAt:new Date().toISOString(),mode:'PostgreSQL READ ONLY',requests:[]};
 for(const path of ['/products/search?q=Meiji%2064','/products/suggest?q=Meiji%2064','/products/search?q=100%25_','/products/search?q=%E6%98%8E%E6%B2%BB','/products/search?q=sua%20cho%20be']){
   const r=await fetch(base+path);assert.equal(r.status,200);
   const body=await r.json();assert.ok(Array.isArray(body.items));
   evidence.requests.push({path,status:r.status,itemCount:body.items.length,hasMore:body.hasMore});
 }
 const r=await fetch(base+'/catalog');assert.equal(r.status,200);const catalog=await r.json();
 evidence.sellingSkus=catalog.products.length;
 evidence.positiveDataAcceptance=catalog.products.length>0?'Not exercised by this read-only probe':'Pending real selling SKU data';
 if(process.argv.includes('--evidence'))await fs.writeFile(new URL('../../specs/phase-03/postgres-readonly.json',import.meta.url),JSON.stringify(evidence,null,2)+'\n');
 console.log(JSON.stringify(evidence));
}catch(error){console.error('Discovery check failed:',error.code??error.name);process.exitCode=1;}
finally{if(server)await new Promise(r=>server.close(r));if(client){await client.query('ROLLBACK');client.release();}await pool.end();}

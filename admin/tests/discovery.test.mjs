import {test} from 'node:test';
import assert from 'node:assert/strict';
import {once} from 'node:events';
import {createApp} from '../server/app.mjs';

test('full search and suggestions share branch-aware pagination and reject malformed input',async()=>{
 const pool={query:async(sql)=>{
  if(sql.includes('FROM public.branches'))return {rowCount:1,rows:[{id:'active-default'}]};
  return {rowCount:3,rows:[1,2,3].map(n=>({id:'sku-'+n,sku_code:'TEST-'+n,name:'Bỉm '+n,category_id:'cat',unit_label:'64 miếng',price_vnd:24000,stock:3}))};
 }};
 const server=createApp(pool).listen(0,'127.0.0.1');if(!server.listening)await once(server,'listening');
 const base='http://127.0.0.1:'+server.address().port+'/api/v1/products';
 try{
  const r=await fetch(base+'/search?q=Meiji%2064&limit=2');assert.equal(r.status,200);
  const body=await r.json();assert.equal(body.branchId,'active-default');assert.equal(body.items.length,2);assert.equal(body.hasMore,true);assert.equal(body.nextOffset,2);
  const s=await fetch(base+'/suggest?q=Meiji%2064');assert.equal(s.status,200);assert.deepEqual((await s.json()).items.map(x=>x.id),['sku-1','sku-2','sku-3']);
  for(const query of ['q=a&offset=-1','q=a&limit=0','q=a&limit=oops','q='+ 'x'.repeat(121)])assert.equal((await fetch(base+'/search?'+query)).status,400);
  assert.equal((await fetch(base+'/search?q=')).status,200);
 }finally{await new Promise(r=>server.close(r));}
});

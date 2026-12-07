import {test} from 'node:test';import assert from 'node:assert/strict';import {once} from 'node:events';
import {createApp} from '../server/app.mjs';
for(const state of ['missing','processing','completed']){
 test('Recovery HTTP contract: '+state,async t=>{
  const pool={query:async(sql,params)=>{
   if(sql.includes('UPDATE public.customer_sessions'))return {rows:[{id:'buyer-a',customer_id:null}]};
   if(sql.includes('SELECT order_id FROM public.order_requests')){assert.deepEqual(params,['buyer-a','test-key']);return {rows:state==='missing'?[]:[{order_id:state==='completed'?'KM261207-1':null}]};}
   if(sql==='SELECT * FROM public.orders WHERE id = $1')return {rows:[{id:'KM261207-1',branch_id:'konni-main',version:1}]};
   return {rows:[]};
  }};
  const server=createApp(pool).listen(0,'127.0.0.1');await once(server,'listening');t.after(()=>new Promise(r=>server.close(r)));
  const res=await fetch(`http://127.0.0.1:${server.address().port}/api/v1/order-requests/test-key`,{headers:{authorization:'Bearer abcdefghijklmnopqrstuvwxyz'}});
  assert.equal(res.status,200);const body=await res.json();
  assert.equal(body.status,state==='missing'?'not_found':state);
  if(state==='completed')assert.deepEqual(body.order.requestContext,{version:1,idempotencyKey:'test-key',branchId:'konni-main'});
  else assert.equal(body.order,null);
 });
}

import {test} from 'node:test';
import assert from 'node:assert/strict';
import {once} from 'node:events';
import {createApp} from '../server/app.mjs';

async function serverTest(t,pool){
 const server=createApp(pool).listen(0,'127.0.0.1');await once(server,'listening');
 t.after(()=>new Promise(resolve=>server.close(resolve)));
 return `http://127.0.0.1:${server.address().port}/api/v1`;
}
for(const endpoint of ['/auth/zalo-verify','/sessions/claim-guest-orders']){
 test(endpoint+' cannot bind a client supplied identity without a trusted verifier',async t=>{
  let queries=0;
  const base=await serverTest(t,{query:async()=>{queries++;throw Error('must not touch identity');}});
  const response=await fetch(base+endpoint,{method:'POST',headers:{'content-type':'application/json'},body:JSON.stringify({zaloUserId:'someone-else',zaloAccessToken:'unverified'})});
  assert.equal(response.status,503);assert.equal((await response.json()).error.code,'IDENTITY_VERIFICATION_UNAVAILABLE');assert.equal(queries,0);
 });
}
test('lookup phone does not grant another session access to an order',async t=>{
 const base=await serverTest(t,{query:async sql=>{
  if(sql.includes('UPDATE public.customer_sessions'))return {rows:[{id:'buyer-a',customer_id:'old-unverified-account'}]};
  if(sql.includes('FROM public.orders WHERE id'))return {rows:[{id:'KM261207-1',recipient_phone:'0912345678',buyer_session_id:'buyer-b',buyer_customer_id:'old-unverified-account'}]};
  throw Error('must not read order details');
 }});
 const response=await fetch(base+'/orders/lookup-verify',{method:'POST',headers:{authorization:'Bearer abcdefghijklmnopqrstuvwxyz','content-type':'application/json'},body:JSON.stringify({orderId:'KM261207-1',recipientPhone:'0912345678'})});
 assert.equal(response.status,404);assert.equal((await response.json()).error.code,'ORDER_NOT_FOUND');
});
test('legacy customer binding cannot widen list access beyond original buyer session',async t=>{
 const base=await serverTest(t,{query:async(sql,params)=>{
  if(sql.includes('UPDATE public.customer_sessions'))return {rows:[{id:'buyer-a',customer_id:'unverified'}]};
  if(sql.includes('SELECT id FROM public.orders')){assert.ok(!sql.includes('buyer_customer_id = $1'));assert.deepEqual(params,['buyer-a']);return {rows:[]};}
  throw Error('Unexpected query');
 }});
 const response=await fetch(base+'/orders',{headers:{authorization:'Bearer abcdefghijklmnopqrstuvwxyz'}});
 assert.equal(response.status,200);assert.deepEqual(await response.json(),{orders:[]});
});

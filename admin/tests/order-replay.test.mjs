import {test} from 'node:test';import assert from 'node:assert/strict';import {once} from 'node:events';
import {createApp} from '../server/app.mjs';
test('Replay POST returns bound receipt; altered payload conflicts; lookup retains original receipt',async t=>{
 let storedHash;const key='same-intent-key';
 const pool={release(){},async connect(){return this;},async query(sql,params=[]){
  if(['BEGIN','COMMIT','ROLLBACK'].includes(sql))return {rows:[]};
  if(sql.includes('UPDATE public.customer_sessions'))return {rows:[{id:'buyer-a',customer_id:null}]};
  if(sql.includes('INSERT INTO public.order_requests')){storedHash??=params[2];return {rows:[]};}
  if(sql.includes('SELECT payload_hash, order_id'))return {rowCount:1,rows:[{payload_hash:storedHash,order_id:'KM261207-1'}]};
  if(sql.includes('SELECT order_id FROM public.order_requests')){assert.deepEqual(params,['buyer-a',key]);return {rows:[{order_id:'KM261207-1'}]};}
  if(sql==='SELECT * FROM public.orders WHERE id = $1')return {rows:[{id:'KM261207-1',branch_id:'konni-main',version:1,order_status:'pending',agreed_payable_vnd:30000}]};
  if(sql.includes('FROM public.order_items')||sql.includes('FROM public.order_customer_confirmations')||sql.includes('FROM public.order_returns')||sql.includes('FROM public.support_tickets')||sql.includes('FROM public.order_status_history'))return {rows:[]};
  throw Error('Replay must not reserve stock or create order again');
 }};
 const server=createApp(pool).listen(0,'127.0.0.1');await once(server,'listening');t.after(()=>new Promise(r=>server.close(r)));
 const base=`http://127.0.0.1:${server.address().port}/api/v1`;
 const headers={authorization:'Bearer abcdefghijklmnopqrstuvwxyz','content-type':'application/json','idempotency-key':key,'x-contract-version':'1'};
 const payload={branchId:'konni-main',recipient:{name:'Buyer Fixture',phone:'0912345678',address:'123 Fixture Street'},items:[{productId:'fixture-product',qty:1}]};
 const send=body=>fetch(base+'/orders',{method:'POST',headers,body:JSON.stringify(body)});
 for(let i=0;i<2;i++){
  const result=await send(payload);assert.equal(result.status,200);
  const receipt=await result.json();assert.equal(receipt.id,'KM261207-1');assert.deepEqual(receipt.requestContext,{version:1,idempotencyKey:key,branchId:'konni-main'});
 }
 const conflict=await send({...payload,items:[{productId:'fixture-product',qty:2}]});assert.equal(conflict.status,409);assert.equal((await conflict.json()).error.code,'IDEMPOTENCY_CONFLICT');
 const recovery=await fetch(base+'/order-requests/'+key,{headers});assert.equal(recovery.status,200);assert.equal((await recovery.json()).order.id,'KM261207-1');
});

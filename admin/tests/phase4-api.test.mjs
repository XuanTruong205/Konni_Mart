import {test} from 'node:test';import assert from 'node:assert/strict';import {once} from 'node:events';
import {createApp} from '../server/app.mjs';

test('zone configuration never invents fees and rejects broad routing keywords',async()=>{
 let inserted;
 const pool={query:async(sql,args=[])=>{
  let rows=[];
  if(sql.includes('FROM public.staff_sessions'))rows=[{id:'staff',is_owner:true,session_id:'s'}];
  else if(sql.includes('FROM public.branches'))rows=[{id:'branch'}];
  else if(sql.includes('INSERT INTO public.delivery_zones')){inserted=args;rows=[{id:'new-zone'}];}
  return {rows,rowCount:rows.length};
 },connect:async()=>({query:(...args)=>pool.query(...args),release(){}})};
 const server=createApp(pool).listen(0,'127.0.0.1');if(!server.listening)await once(server,'listening');
 const base='http://127.0.0.1:'+server.address().port+'/api/v1/admin/operations/zones/upsert';
 const good={branch_id:'branch',name:'Phường Cam Linh',districtName:'Cam Ranh',wardKeywords:['Cam Linh'],baseFeeVnd:0,freeShipThresholdVnd:0,minOrderVnd:0};
 const post=async body=>fetch(base,{method:'POST',headers:{authorization:'Bearer '+'a'.repeat(64),'content-type':'application/json'},body:JSON.stringify(body)});
 try{
  for(const field of ['baseFeeVnd','freeShipThresholdVnd','minOrderVnd']){const missing={...good};delete missing[field];assert.equal((await post(missing)).status,400);}
  assert.equal((await post({...good,baseFeeVnd:1.5})).status,400);
  assert.equal((await post({...good,wardKeywords:['Cam Ranh']})).status,400);
  assert.equal((await post(good)).status,201);assert.equal(inserted[5],0);assert.equal(inserted[6],0);assert.equal(inserted[7],0);
 }finally{await new Promise(r=>server.close(r));}
});

test('address verification never accepts a city-only keyword as a ward match',async()=>{
 const previous=process.env.KONNI_SCHEDULED_DELIVERY;process.env.KONNI_SCHEDULED_DELIVERY='1';
 let writes=0;
 const pool={query:async sql=>{
  let rows=[];
  if(sql.includes('public.customer_sessions'))rows=[{id:'buyer'}];
  else if(sql.includes('FROM public.delivery_zones'))rows=[{id:'11111111-1111-4111-8111-111111111111',branch_id:'branch',name:'Phường Cam Linh',district_name:'Cam Ranh',ward_keywords:['Cam Ranh']}];
  else if(sql.includes('INSERT INTO public.address_verifications')){writes++;rows=[{id:'verification',expires_at:new Date(Date.now()+60000)}];}
  return {rows,rowCount:rows.length};
 }};
 const server=createApp(pool).listen(0,'127.0.0.1');if(!server.listening)await once(server,'listening');
 try{
  const r=await fetch('http://127.0.0.1:'+server.address().port+'/api/v1/delivery/verify-address',{method:'POST',headers:{'content-type':'application/json',authorization:'Bearer '+'b'.repeat(48)},body:JSON.stringify({areaId:'11111111-1111-4111-8111-111111111111',branchId:'branch',address:'35 Đường 22/8, Cam Ranh'})});
  assert.equal(r.status,200);assert.equal((await r.json()).status,'out_of_zone');assert.equal(writes,0);
 }finally{await new Promise(r=>server.close(r));if(previous===undefined)delete process.env.KONNI_SCHEDULED_DELIVERY;else process.env.KONNI_SCHEDULED_DELIVERY=previous;}
});

test('quote rejects an address outside the named zone and merged SKU quantity above 99',async()=>{
 let writes=0;
 const pool={query:async sql=>{
  let rows=[];
  if(sql.includes('public.customer_sessions'))rows=[{id:'buyer'}];
  else if(sql.includes('FROM public.branches'))rows=[{id:'branch',accepting_new_orders:true}];
  else if(sql.includes('FROM public.products p'))rows=[{id:'sku',sku_code:'TEST',name:'Test',category_id:'baby',unit_label:'Gói',unit_price_vnd:24000,active:true,is_selling:true,online_available_qty:200,substitution_policy:'no_substitution'}];
  else if(sql.includes('FROM public.delivery_zones'))rows=[{id:'zone',name:'Phường Cam Linh',district_name:'Cam Ranh',ward_keywords:['Cam Linh'],base_fee_vnd:0,free_ship_threshold_vnd:0,min_order_vnd:0}];
  else if(sql.includes('INSERT INTO public.checkout_quotes')){writes++;rows=[{expires_at:new Date(Date.now()+60000)}];}
  return {rows,rowCount:rows.length};
 }};
 const server=createApp(pool).listen(0,'127.0.0.1');if(!server.listening)await once(server,'listening');
 const post=body=>fetch('http://127.0.0.1:'+server.address().port+'/api/v1/checkout/quote',{method:'POST',headers:{'content-type':'application/json',authorization:'Bearer '+'b'.repeat(48)},body:JSON.stringify(body)});
 const common={branchId:'branch',deliveryArea:'Phường Cam Linh',deliveryAddress:'35 Đường 22/8, Cam Ranh',items:[{productId:'sku',qty:1}]};
 try{
  let r=await post(common);assert.equal(r.status,409);assert.equal((await r.json()).error.code,'ADDRESS_OUT_OF_ZONE');
  r=await post({...common,items:[{productId:'sku',qty:99},{productId:'sku',qty:99}]});assert.equal(r.status,400);assert.equal((await r.json()).error.code,'INVALID_CART_ITEM');assert.equal(writes,0);
  r=await post({...common,deliveryAddress:'35 Đường 22/8, Phường Cam Linh'});assert.equal(r.status,200);assert.equal((await r.json()).shipping,0);assert.equal(writes,1);
 }finally{await new Promise(r=>server.close(r));}
});

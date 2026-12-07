import { branchAcceptanceDatabase } from './database-target.mjs';
import { describe, it, before, after } from 'node:test';
import assert from 'node:assert/strict';
import { once } from 'node:events';
import { createServer } from 'node:http';
import fs from 'node:fs/promises';
import { randomUUID, scryptSync, createHash } from 'node:crypto';
import { createPool, withTransaction } from '../server/db.mjs';
import { createApp } from '../server/app.mjs';

const acceptanceDatabase = branchAcceptanceDatabase();
describe('Phase 1 PostgreSQL scoped checkout / recovery / Admin acceptance', {skip:!acceptanceDatabase},()=>{
  const suffix=randomUUID();
  const branchId='acceptance-'+suffix, skuId='sku-'+suffix, categoryId='cat-'+suffix, slotId='slot-'+suffix;
  const zoneId=randomUUID(), staffId=randomUUID();
  const sessionIds=[];
  const zoneName='Phường Cam Linh, Cam Ranh (kiểm thử)';
  let pool, server, base, fixturesCreated=false, evidence;
  const previousScheduled=process.env.KONNI_SCHEDULED_DELIVERY;

  before(async()=>{
    pool=createPool(acceptanceDatabase);
    // Every mutable fixture belongs to one randomly generated branch. No seed
    // SKU, default branch, store zone or existing slot capacity is modified.
    await withTransaction(pool,async db=>{
      await db.query('INSERT INTO public.branches(id,code,name,address,support_phone) VALUES($1,$1,$2,$3,$4)',[branchId,'KONNI MART — kiểm thử cách ly','35 Đường 22/8, Cam Ranh','0900000000']);
      await db.query('INSERT INTO public.branch_operational_configs(branch_id) VALUES($1)',[branchId]);
      await db.query('INSERT INTO public.categories(id,name,active) VALUES($1,$2,false)',[categoryId,'Danh mục kiểm thử '+suffix]);
      await db.query(`INSERT INTO public.products(id,sku_code,category_id,name,unit_label,base_price_vnd,compare_at_price_vnd,image_url)
        VALUES($1,$1,$2,'Sản phẩm kiểm thử độc lập','1 hộp',24000,24000,'')`,[skuId,categoryId]);
      await db.query('INSERT INTO public.branch_products(branch_id,product_id,on_hand_qty,regular_price_vnd,is_selling) VALUES($1,$2,10,24000,true)',[branchId,skuId]);
      await db.query(`INSERT INTO public.delivery_zones(id,code,name,branch_id,district_name,ward_keywords,base_fee_vnd,free_ship_threshold_vnd,min_order_vnd)
        VALUES($1,$2,$3,$4,'Cam Ranh',ARRAY['cam linh'],15000,300000,0)`,[zoneId,'zone-'+suffix,zoneName,branchId]);
      await db.query(`INSERT INTO public.delivery_slot_templates(id,branch_id,label,start_time,end_time,default_capacity)
        VALUES($1,$2,'08:00 - 10:00','08:00','10:00',1)`,[slotId,branchId]);
    });
    fixturesCreated=true;process.env.KONNI_SCHEDULED_DELIVERY='1';
    server=createApp(pool).listen(0,'127.0.0.1');if(!server.listening)await once(server,'listening');
    base=`http://127.0.0.1:${server.address().port}/api/v1`;
  });
  after(async()=>{
    if(previousScheduled===undefined)delete process.env.KONNI_SCHEDULED_DELIVERY;else process.env.KONNI_SCHEDULED_DELIVERY=previousScheduled;
    if(server)await new Promise(r=>server.close(r));
    if(!pool)return;
    try{
      if(fixturesCreated)await withTransaction(pool,async db=>{
        // Cleanup only this run's branch and IDs, including a committed order
        // even if its HTTP response was lost before the test captured its ID.
        await db.query('DELETE FROM public.stock_movements WHERE branch_id=$1',[branchId]);
        await db.query('DELETE FROM public.outbox_events WHERE branch_id=$1',[branchId]);
        await db.query('DELETE FROM public.audit_logs WHERE branch_id=$1 OR actor_staff_id=$2',[branchId,staffId]);
        await db.query('DELETE FROM public.orders WHERE branch_id=$1',[branchId]);
        await db.query('DELETE FROM public.checkout_quotes WHERE branch_id=$1',[branchId]);
        await db.query('DELETE FROM public.address_verifications WHERE branch_id=$1',[branchId]);
        await db.query('DELETE FROM public.delivery_zones WHERE branch_id=$1',[branchId]);
        await db.query('DELETE FROM public.branches WHERE id=$1',[branchId]);
        await db.query('DELETE FROM public.products WHERE id=$1',[skuId]);
        await db.query('DELETE FROM public.categories WHERE id=$1',[categoryId]);
        await db.query('DELETE FROM public.staff_users WHERE id=$1',[staffId]);
        await db.query('DELETE FROM public.customer_sessions WHERE id=ANY($1::uuid[])',[sessionIds]);
      });
    }finally{await pool.end();}
    if(evidence){
      await fs.mkdir('test-results',{recursive:true});
      await fs.writeFile('test-results/phase1-order-evidence.json',JSON.stringify({...evidence,fixturesCleaned:true,completedAt:new Date().toISOString()},null,2)+'\n');
    }
  });
  async function bootstrap(){
    const res=await fetch(base+'/sessions/bootstrap',{method:'POST',headers:{'content-type':'application/json'},body:'{"channel":"web_mobile"}'});
    assert.equal(res.status,201);const {sessionToken}=await res.json();assert.ok(sessionToken);
    const session=(await pool.query('SELECT id FROM public.customer_sessions WHERE token_hash=$1',[createHash('sha256').update(sessionToken).digest('hex')])).rows[0];
    assert.ok(session);sessionIds.push(session.id);
    return {'content-type':'application/json',authorization:'Bearer '+sessionToken,'x-contract-version':'1'};
  }
  it('concurrent retry and lost-response recovery share one order, one stock hold and one slot; Admin sees the same order; cancel releases once',async()=>{
    const headers=await bootstrap();
    const post=(path,body,extra={})=>fetch(base+path,{method:'POST',headers:{...headers,...extra},body:JSON.stringify(body)});
    const areaResponse=await fetch(base+'/delivery/areas?branchId='+branchId);assert.equal(areaResponse.status,200);
    assert.ok((await areaResponse.json()).areas.some(a=>a.id===zoneId));
    const address='35 Đường 22/8, Phường Cam Linh, Cam Ranh';
    const outside=await post('/delivery/verify-address',{areaId:zoneId,address:'123 Đường Ngoài Phạm Vi'});assert.equal((await outside.json()).status,'out_of_zone');
    const verifiedResponse=await post('/delivery/verify-address',{areaId:zoneId,address});assert.equal(verifiedResponse.status,200);
    const verified=await verifiedResponse.json();assert.equal(verified.status,'verified');
    const tomorrow=new Date(Date.now()+86400000).toLocaleDateString('en-CA',{timeZone:'Asia/Ho_Chi_Minh'});
    const slotsResponse=await fetch(base+'/delivery/slots?'+new URLSearchParams({areaId:zoneId,date:tomorrow}));assert.equal(slotsResponse.status,200);
    const slot=(await slotsResponse.json()).slots.find(s=>s.available);assert.ok(slot);
    const delivery={areaId:zoneId,verificationId:verified.verificationId,slotId:slot.id};
    const items=[{productId:skuId,qty:3,isMustHave:false}];
    const quoteResponse=await post('/checkout/quote',{branchId,items,deliveryArea:zoneName,delivery});assert.equal(quoteResponse.status,200);
    const quote=await quoteResponse.json();assert.equal(quote.subtotal,72000);assert.equal(quote.total,87000);
    const payload={branchId,items,deliveryArea:zoneName,delivery,expectedFingerprint:quote.fingerprint,paymentMethod:'cod',recipient:{name:'Khách kiểm thử',phone:'0912345678',address}};
    const key='acceptance-'+suffix;
    const submit=(body=payload,k=key)=>post('/orders',body,{'idempotency-key':k});
    // Consume the committed response, then drop its client connection.
    // A concurrent direct request carries the same immutable purchase intent.
    let upstreamStatus;
    const dropProxy=createServer(async (_req,res)=>{
      try {
        const committed=await submit();upstreamStatus=committed.status;
        await committed.arrayBuffer();res.destroy();
      } catch { res.destroy(); }
    }).listen(0,'127.0.0.1');
    if(!dropProxy.listening)await once(dropProxy,'listening');
    let results;
    try {
      results=await Promise.allSettled([
        fetch('http://127.0.0.1:'+dropProxy.address().port+'/drop',{method:'POST'}),submit(),
      ]);
    }finally{await new Promise(resolve=>dropProxy.close(resolve));}
    assert.equal(results[0].status,'rejected');assert.equal(results[1].status,'fulfilled');
    assert.deepEqual([upstreamStatus,results[1].value.status].sort(),[200,201]);
    const order=await results[1].value.json();const id=order.id;
    assert.deepEqual(order.requestContext,{version:1,idempotencyKey:key,branchId});
    const replay=await submit();assert.equal(replay.status,200);assert.equal((await replay.json()).id,id);
    const recoveredResponse=await fetch(base+'/order-requests/'+key,{headers});assert.equal(recoveredResponse.status,200);
    const recovered=await recoveredResponse.json();assert.equal(recovered.status,'completed');assert.equal(recovered.order.id,id);assert.deepEqual(recovered.order.requestContext,order.requestContext);
    const dbOrders=await pool.query('SELECT id FROM public.orders WHERE branch_id=$1',[branchId]);assert.deepEqual(dbOrders.rows,[{id}]);
    const stock=async()=>(await pool.query('SELECT on_hand_qty,reserved_qty FROM public.branch_products WHERE branch_id=$1 AND product_id=$2',[branchId,skuId])).rows[0];
    assert.deepEqual(await stock(),{on_hand_qty:10,reserved_qty:3});
    const capacity=async()=>(await pool.query('SELECT booked_count FROM public.delivery_slot_capacities WHERE branch_id=$1',[branchId])).rows;
    assert.deepEqual(await capacity(),[{booked_count:1}]);
    const conflict=await submit({...payload,recipient:{...payload.recipient,note:'Different intent'}});assert.equal(conflict.status,409);assert.equal((await conflict.json()).error.code,'IDEMPOTENCY_CONFLICT');
    const full=await submit(payload,key+'-new');assert.equal(full.status,409);assert.equal((await full.json()).error.code,'DELIVERY_SLOT_UNAVAILABLE');
    assert.deepEqual(await stock(),{on_hand_qty:10,reserved_qty:3});
    const other=await bootstrap();const hidden=await fetch(base+'/orders/'+id,{headers:other});assert.equal(hidden.status,404);
    const hiddenRequest=await fetch(base+'/order-requests/'+key,{headers:other});assert.equal((await hiddenRequest.json()).status,'not_found');
    const staffEmail=staffId+'@example.invalid',password=randomUUID(),salt=randomUUID();
    await pool.query('INSERT INTO public.staff_users(id,email,full_name,password_hash) VALUES($1,$2,$3,$4)',[staffId,staffEmail,'Acceptance verifier',['scrypt',salt,scryptSync(password,salt,64).toString('hex')].join('$')]);
    await pool.query('INSERT INTO public.staff_branch_roles(staff_id,branch_id,role) VALUES($1,$2,$3)',[staffId,branchId,'branch_manager']);
    const login=await fetch(base+'/admin/auth/login',{method:'POST',headers:{'content-type':'application/json'},body:JSON.stringify({email:staffEmail,password})});assert.equal(login.status,200);
    const staffHeaders={'content-type':'application/json',authorization:'Bearer '+(await login.json()).token};
    const adminResponse=await fetch(base+'/admin/orders?branch_id='+branchId,{headers:staffHeaders});assert.equal(adminResponse.status,200);
    const adminOrder=(await adminResponse.json()).items.find(o=>o.id===id);assert.ok(adminOrder);
    const claim=()=>fetch(base+'/admin/orders/'+id+'/claim',{method:'POST',headers:staffHeaders,body:JSON.stringify({branch_id:branchId,expectedVersion:adminOrder.version})});
    assert.equal((await claim()).status,200);const stale=await claim();assert.equal(stale.status,409);assert.equal((await stale.json()).error.code,'VERSION_CONFLICT');
    const detail=await fetch(base+'/orders/'+id,{headers});assert.equal((await detail.json()).statuses.order,'confirmed');
    const cancel=()=>post('/orders/'+id+'/cancel',{reason:'Hoàn tất nghiệm thu fixture'},{'idempotency-key':key+'-cancel'});
    assert.equal((await cancel()).status,200);assert.equal((await cancel()).status,200);
    assert.deepEqual(await stock(),{on_hand_qty:10,reserved_qty:0});assert.deepEqual(await capacity(),[{booked_count:0}]);
    evidence={
      branchId,appApiOrderId:order.id,recoveredOrderId:recovered.order.id,
      databaseOrderId:dbOrders.rows[0].id,adminApiOrderId:adminOrder.id,
      concurrentResponses:[upstreamStatus,results[1].value.status].sort(),
      droppedResponse:true,orderCount:dbOrders.rowCount,reservedAfterCommit:3,
      slotBookedAfterCommit:1,reservedAfterCancel:0,slotBookedAfterCancel:0,
      replayReturnsSameOrder:true,staleClaimRejected:true,otherSessionDenied:true,
    };
  });
});

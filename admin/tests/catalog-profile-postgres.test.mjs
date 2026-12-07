import {test} from 'node:test';
import assert from 'node:assert/strict';
import {randomUUID,scryptSync,createHash} from 'node:crypto';
import {once} from 'node:events';
import fs from 'node:fs/promises';
import {createPool,withTransaction} from '../server/db.mjs';
import {createApp} from '../server/app.mjs';
import {isolatedTestDatabase} from './database-target.mjs';

let target;
const shared=process.env.KONNI_PHASE2_PROFILE_TEST==='1';
if(shared){
 try{const u=new URL(process.env.DATABASE_URL);if(!['postgres:','postgresql:'].includes(u.protocol))throw Error();target=process.env.DATABASE_URL;}
 catch{throw Error('Phase 2 shared fixture database is not configured; connection values are not logged.');}
}else target=isolatedTestDatabase();

test('Phase 2 PostgreSQL: profile RBAC/version, SKU snapshot and CMS publish/rollback preserve branch data',{skip:!target,timeout:120000},async()=>{
 await fs.rm('test-results/phase2-postgres.json',{force:true});
 const pool=createPool(target),suffix=randomUUID(),a='p2-'+suffix,b='p2-other-'+suffix;
 const category='p2-cat-'+suffix,sku='p2-sku-'+suffix,other='p2-other-sku-'+suffix;
 const staff=randomUUID(),zone=randomUUID(),email=staff+'@example.invalid',password=randomUUID(),salt=randomUUID();
 let server,base,created=false,buyerId,evidence;
 const previous=process.env.KONNI_SCHEDULED_DELIVERY;delete process.env.KONNI_SCHEDULED_DELIVERY;
 try{
  await withTransaction(pool,async db=>{
   for(const id of [a,b]){
    await db.query("INSERT INTO public.branches(id,code,name,address,support_phone) VALUES($1,$1,'[TEST] Phase 2','Test only','0900000000')",[id]);
    await db.query('INSERT INTO public.branch_operational_configs(branch_id) VALUES($1)',[id]);
   }
   await db.query("INSERT INTO public.categories(id,name,active) VALUES($1,'[TEST] Phase 2',false)",[category]);
   for(const id of [sku,other]){
    await db.query("INSERT INTO public.products(id,sku_code,category_id,name,unit_label,base_price_vnd,compare_at_price_vnd,image_url) VALUES($1,$1,$2,'[TEST] SKU Phase 2','64 miếng',24000,24000,'')",[id,category]);
    await db.query('INSERT INTO public.branch_products(branch_id,product_id,on_hand_qty,regular_price_vnd,is_selling) VALUES($1,$2,8,24000,true)',[a,id]);
   }
   await db.query('INSERT INTO public.branch_products(branch_id,product_id,on_hand_qty,regular_price_vnd,is_selling) VALUES($1,$2,8,24000,true)',[b,sku]);
   await db.query("INSERT INTO public.staff_users(id,email,full_name,password_hash) VALUES($1,$2,'[TEST] Profile editor',$3)",[staff,email,['scrypt',salt,scryptSync(password,salt,64).toString('hex')].join('$')]);
   await db.query("INSERT INTO public.staff_branch_roles(staff_id,branch_id,role) VALUES($1,$2,'content_editor')",[staff,a]);
   await db.query("INSERT INTO public.delivery_zones(id,code,name,branch_id,district_name,ward_keywords,base_fee_vnd,free_ship_threshold_vnd,min_order_vnd) VALUES($1,$2,'[TEST] Delivery',$3,'Test',ARRAY['test'],0,0,0)",[zone,'p2-zone-'+suffix,a]);
  });created=true;
  server=createApp(pool).listen(0,'127.0.0.1');if(!server.listening)await once(server,'listening');base='http://127.0.0.1:'+server.address().port+'/api/v1';
  const login=await fetch(base+'/admin/auth/login',{method:'POST',headers:{'content-type':'application/json'},body:JSON.stringify({email,password})});assert.equal(login.status,200);
  const token=(await login.json()).token;
  const admin=(path,body)=>fetch(base+'/admin'+path,{method:body?'POST':'GET',headers:{'content-type':'application/json',authorization:'Bearer '+token},...(body?{body:JSON.stringify({branch_id:a,reason:'Nghiệm thu Phase 2',...body})}:{})});
  const groupResponse=await admin('/catalog/groups/upsert',{name:'[TEST] Nhóm bỉm',categoryId:category});assert.equal(groupResponse.status,200);const group=await groupResponse.json();
  const profile={expectedVersion:'1',productGroupId:group.id,variantLabel:'M · 64 miếng',variantAttributes:{size:'M',pack:'64 miếng'},targetMarket:'Nhật Bản',substitutionPolicy:'explicit_customer_approval_only',gallery:['/front.png','/back.png']};
  const denied=await admin('/catalog/products/'+sku+'/metadata',profile);assert.equal(denied.status,403);
  await pool.query("INSERT INTO public.staff_branch_roles(staff_id,branch_id,role) VALUES($1,$2,'content_editor')",[staff,b]);
  const save=await admin('/catalog/products/'+sku+'/metadata',profile);assert.equal(save.status,200);let saved=await save.json();assert.equal(saved.target_market,'Nhật Bản');assert.equal(saved.origin,'');
  assert.equal((await admin('/catalog/products/'+sku+'/metadata',profile)).status,409);
  const duplicate=await admin('/catalog/products/'+other+'/metadata',profile);assert.equal(duplicate.status,409);
  assert.equal((await admin('/catalog/products/'+other+'/metadata',{...profile,variantLabel:'L · 64 miếng',variantAttributes:{size:'L'}})).status,200);
  const roleResults={};
  for(const role of ['owner','branch_manager','picker','warehouse','shipper','cskh','accountant','content_editor']){
   await pool.query('UPDATE public.staff_users SET is_owner=$2 WHERE id=$1',[staff,role==='owner']);
   await pool.query('UPDATE public.staff_branch_roles SET role=$2 WHERE staff_id=$1',[staff,role]);
   const r=await admin('/catalog/products/'+sku+'/metadata',{expectedVersion:saved.metadataVersion,targetMarket:'Nhật Bản'});
   const allowed=['owner','branch_manager','warehouse','content_editor'].includes(role);assert.equal(r.status,allowed?200:403);roleResults[role]=r.status;if(allowed)saved=await r.json();
  }
  const stock=(await pool.query('SELECT on_hand_qty,regular_price_vnd FROM public.branch_products WHERE branch_id=$1 AND product_id=$2',[a,sku])).rows[0];assert.deepEqual(stock,{on_hand_qty:8,regular_price_vnd:24000});
  const cms={heroTitle:'[TEST] Một',storeName:'KONNI MART',blocks:[{id:'hero',order:0,visible:true}],banners:[{id:'test-banner',title:'[TEST]',image:'/front.png',target:'product:'+sku,active:true}],featuredProductIds:[sku]};
  const draft=async content=>{const r=await admin('/cms/drafts',{contentJson:content});assert.equal(r.status,201);return r.json();};
  const first=await draft(cms);const firstPublish=await admin('/cms/revisions/'+first.id+'/publish',{expectedVersion:first.version,expectedPublishedId:null});assert.equal(firstPublish.status,201);const published=await firstPublish.json();
  const staleSave=await admin('/cms/revisions/'+first.id+'/save',{expectedVersion:1,contentJson:{heroTitle:'Không ghi đè'}});assert.equal(staleSave.status,404);
  const second=await draft({heroTitle:'[TEST] Hai'});
  const two=await admin('/cms/revisions/'+second.id+'/publish',{expectedVersion:second.version,expectedPublishedId:published.id});assert.equal(two.status,201);const publishedTwo=await two.json();
  const third=await draft({heroTitle:'[TEST] Xung đột'});assert.equal((await admin('/cms/revisions/'+third.id+'/publish',{expectedVersion:third.version,expectedPublishedId:published.id})).status,409);
  const archivedResponse=await admin('/cms/revisions/'+published.id+'?branch_id='+encodeURIComponent(a));assert.equal(archivedResponse.status,200);const archived=await archivedResponse.json();
  const rollbackResponse=await admin('/cms/revisions/'+published.id+'/rollback',{expectedVersion:archived.version,expectedPublishedId:publishedTwo.id});assert.equal(rollbackResponse.status,201);const rollback=await rollbackResponse.json();assert.equal(rollback.content_json.heroTitle,'[TEST] Một');
  const bad=await draft({featuredProductIds:['missing-'+suffix]});assert.ok(bad.issues.length);assert.equal((await admin('/cms/revisions/'+bad.id+'/publish',{expectedVersion:bad.version,expectedPublishedId:rollback.id})).status,400);
  const legacy=await admin('/cms/publish',{titleNote:'Nghiệm thu giữ block',heroTitle:'[TEST] Legacy'});assert.equal(legacy.status,201);const legacyPublished=await legacy.json();assert.deepEqual(legacyPublished.content_json.banners,cms.banners);assert.deepEqual(legacyPublished.content_json.blocks,cms.blocks);
  const workspaceResponse=await admin('/catalog/workspace?branch_id='+a);assert.equal(workspaceResponse.status,200);assert.ok((await workspaceResponse.json()).groups.some(g=>g.id===group.id));
  const catalogResponse=await fetch(base+'/catalog?branch_id='+a);const catalog=await catalogResponse.json();assert.equal(catalog.catalogSchemaVersion,2);assert.equal(catalog.products.find(p=>p.id===sku).purchaseEligibility.allowed,true);
  const bootstrap=await fetch(base+'/sessions/bootstrap',{method:'POST',headers:{'content-type':'application/json'},body:'{"channel":"web_mobile"}'});assert.equal(bootstrap.status,201);const buyerToken=(await bootstrap.json()).sessionToken;
  buyerId=(await pool.query('SELECT id FROM public.customer_sessions WHERE token_hash=$1',[createHash('sha256').update(buyerToken).digest('hex')])).rows[0].id;
  const headers={'content-type':'application/json',authorization:'Bearer '+buyerToken,'x-contract-version':'1'};
  const body={branchId:a,items:[{productId:sku,qty:1}],deliveryArea:'[TEST] Delivery'};
  const quoteResponse=await fetch(base+'/checkout/quote',{method:'POST',headers,body:JSON.stringify(body)});assert.equal(quoteResponse.status,200);let quote=await quoteResponse.json();assert.equal(quote.items[0].unit,'M · 64 miếng');
  const change=await admin('/catalog/products/'+sku+'/metadata',{expectedVersion:saved.metadataVersion,variantAttributes:{size:'M',stage:'fixture-before-order'}});assert.equal(change.status,200);saved=await change.json();
  const submit=(fp,key)=>fetch(base+'/orders',{method:'POST',headers:{...headers,'idempotency-key':key},body:JSON.stringify({...body,expectedFingerprint:fp,paymentMethod:'cod',recipient:{name:'[TEST] Phase 2',phone:'0912345678',address:'[TEST] Address'}})});
  const stale=await submit(quote.fingerprint,'p2-stale-'+suffix);assert.equal(stale.status,409);assert.equal((await stale.json()).error.code,'QUOTE_CHANGED');
  const refreshed=await fetch(base+'/checkout/quote',{method:'POST',headers,body:JSON.stringify(body)});assert.equal(refreshed.status,200);quote=await refreshed.json();
  const orderResponse=await submit(quote.fingerprint,'p2-'+suffix);assert.equal(orderResponse.status,201);const order=await orderResponse.json();
  const line=(await pool.query('SELECT sku_snapshot,unit_label_snapshot,product_profile_snapshot FROM public.order_items WHERE order_id=$1',[order.id])).rows[0];assert.equal(line.sku_snapshot,sku);assert.equal(line.unit_label_snapshot,quote.items[0].unit);
  assert.equal(line.product_profile_snapshot.variantAttributes.stage,'fixture-before-order');
  const changedAfter=await admin('/catalog/products/'+sku+'/metadata',{expectedVersion:saved.metadataVersion,variantAttributes:{size:'M',stage:'fixture-after-order'}});assert.equal(changedAfter.status,200);
  const orderDetail=await fetch(base+'/orders/'+order.id,{headers});assert.equal(orderDetail.status,200);assert.equal((await orderDetail.json()).lines[0].profile.variantAttributes.stage,'fixture-before-order');
  const cancel=await fetch(base+'/orders/'+order.id+'/cancel',{method:'POST',headers:{...headers,'idempotency-key':'cancel-p2-'+suffix},body:'{"reason":"[TEST] Xong nghiệm thu"}'});assert.equal(cancel.status,200);
  await pool.query('UPDATE public.products SET active=false WHERE id=$1',[sku]);
  const changed=await (await fetch(base+'/catalog?branch_id='+a)).json();assert.deepEqual(changed.cms.content_json.featuredProductIds,[]);assert.deepEqual(changed.cms.content_json.banners,[]);
  const invalidRollback=await admin('/cms/revisions/'+published.id+'/rollback',{expectedVersion:archived.version,expectedPublishedId:legacyPublished.id});assert.equal(invalidRollback.status,400);
  const auditCount=(await pool.query('SELECT count(*)::int AS n FROM public.audit_logs WHERE actor_staff_id=$1',[staff])).rows[0].n;assert.ok(auditCount>=10);
  evidence={orderId:order.id,quoteUnit:quote.items[0].unit,orderUnit:line.unit_label_snapshot,roleResults,profileDidNotAlterStockOrPrice:true,quoteStaleAfterProfileChange:true,snapshotImmutable:true,cmsRollbackVerified:true,stalePublishRejected:true,invalidReferencesRejected:true,unavailableLinksFiltered:true,auditEvents:auditCount};
 }finally{
  if(previous===undefined)delete process.env.KONNI_SCHEDULED_DELIVERY;else process.env.KONNI_SCHEDULED_DELIVERY=previous;
  if(server)await new Promise(r=>server.close(r));
  try{if(created)await withTransaction(pool,async db=>{
   await db.query('DELETE FROM public.audit_logs WHERE actor_staff_id=$1',[staff]);
   await db.query('DELETE FROM public.outbox_events WHERE branch_id=ANY($1::text[])',[[a,b]]);
   await db.query('DELETE FROM public.stock_movements WHERE branch_id=ANY($1::text[])',[[a,b]]);
   await db.query('DELETE FROM public.orders WHERE branch_id=ANY($1::text[])',[[a,b]]);
   await db.query('DELETE FROM public.checkout_quotes WHERE branch_id=ANY($1::text[])',[[a,b]]);
   await db.query('DELETE FROM public.delivery_zones WHERE branch_id=ANY($1::text[])',[[a,b]]);
   await db.query('DELETE FROM public.branches WHERE id=ANY($1::text[])',[[a,b]]);
   await db.query('DELETE FROM public.products WHERE id=ANY($1::text[])',[[sku,other]]);
   await db.query('DELETE FROM public.product_groups WHERE category_id=$1',[category]);
   await db.query('DELETE FROM public.categories WHERE id=$1',[category]);
   await db.query('DELETE FROM public.staff_users WHERE id=$1',[staff]);
   if(buyerId)await db.query('DELETE FROM public.customer_sessions WHERE id=$1',[buyerId]);
  });}finally{await pool.end();}
  if(evidence){await fs.mkdir('test-results',{recursive:true});await fs.writeFile('test-results/phase2-postgres.json',JSON.stringify({status:'passed',mode:shared?'shared_database_scoped_branches':'isolated_project',branchId:a,completedAt:new Date().toISOString(),...evidence,fixturesCleaned:true},null,2)+'\n');}
 }
});

import {test} from 'node:test';
import assert from 'node:assert/strict';
import {once} from 'node:events';
import {createApp} from '../server/app.mjs';

test('catalog exposes explicit SKU variant/gallery and refuses incomplete grouped SKU without inventing origin',async()=>{
 const pool={query:async sql=>{
  let rows=[];
  if(sql.includes('FROM public.branches'))rows=[{id:'test-branch',name:'Test',accepting_new_orders:true}];
  else if(sql.includes('FROM public.products p'))rows=[{
   id:'size-m',sku_code:'TEST-M',product_group_id:'group-test',category_id:'test-category',name:'Bỉm kiểm thử',
   unit_label:'64 miếng',brand:'',origin:'',sale_mode:'unit',price_vnd:24000,stock:3,price_version:'2',
   variant_label:'',variant_attributes:{size:'M'},target_market:'Nhật Bản',import_channel:'',
   image_url:'/m.png',gallery_urls:['/m.png','/back.png'],substitution_policy:'explicit_customer_approval_only',
  }];
  else if(sql.includes('FROM public.categories'))rows=[{id:'test-category',name:'Bỉm & tã',active:true}];
  return {rows,rowCount:rows.length};
 }};
 const server=createApp(pool).listen(0,'127.0.0.1');if(!server.listening)await once(server,'listening');
 try{
  const response=await fetch('http://127.0.0.1:'+server.address().port+'/api/v1/catalog');assert.equal(response.status,200);
  const catalog=await response.json();assert.equal(catalog.catalogSchemaVersion,2);
  const product=catalog.products[0];assert.deepEqual(product.gallery_urls,['/m.png','/back.png']);
  assert.equal(product.origin,'');assert.equal(product.target_market,'Nhật Bản');
  assert.equal(product.purchaseEligibility.allowed,false);assert.ok(product.purchaseEligibility.reasons.includes('VARIANT_LABEL_REQUIRED'));
 }finally{await new Promise(r=>server.close(r));}
});

test('legacy CMS publish preserves existing blocks and banners when changing hero text',async()=>{
 const content={storeName:'KONNI MART',heroTitle:'Cũ',blocks:[{id:'hero',order:0,visible:true}],banners:[{id:'store',title:'Cửa hàng',image:'/store.png',target:'all',active:true}]};
 let inserted;
 const pool={query:async(sql,args=[])=>{
  let rows=[];
  if(sql.includes('FROM public.staff_sessions'))rows=[{id:'staff',is_owner:true,session_id:'session'}];
  else if(sql.includes('FROM public.branches'))rows=[{id:'branch'}];
  else if(sql.includes('FROM public.cms_revisions'))rows=[{id:'1',branch_id:'branch',status:'published',content_json:content,version:1}];
  else if(sql.includes('INSERT INTO public.cms_revisions')){inserted=JSON.parse(args[2]);rows=[{id:'2',content_json:inserted,version:1}];}
  return {rows,rowCount:rows.length};
 },connect:async()=>({query:(...args)=>pool.query(...args),release(){}})};
 const server=createApp(pool).listen(0,'127.0.0.1');if(!server.listening)await once(server,'listening');
 try{
  const r=await fetch('http://127.0.0.1:'+server.address().port+'/api/v1/admin/cms/publish',{method:'POST',headers:{'content-type':'application/json',authorization:'Bearer '+'a'.repeat(64)},body:JSON.stringify({branch_id:'branch',titleNote:'Đổi tiêu đề',heroTitle:'Mới'})});
  assert.equal(r.status,201);assert.deepEqual(inserted.blocks,content.blocks);assert.deepEqual(inserted.banners,content.banners);assert.equal(inserted.storeName,'KONNI MART');assert.equal(inserted.heroTitle,'Mới');
 }finally{await new Promise(r=>server.close(r));}
});

test('quote rejects incomplete variant before persisting a quote',async()=>{
 let writes=0;
 const pool={query:async sql=>{
  let rows=[];
  if(sql.includes('public.customer_sessions'))rows=[{id:'buyer',customer_id:null}];
  else if(sql.includes('FROM public.branches'))rows=[{id:'branch',accepting_new_orders:true}];
  else if(sql.includes('FROM public.products p'))rows=[{id:'incomplete',sku_code:'TEST',name:'Test',category_id:'test',unit_label:'64 miếng',product_group_id:'group',variant_label:'',unit_price_vnd:24000,active:true,is_selling:true,online_available_qty:8,substitution_policy:'explicit_customer_approval_only'}];
  if(sql.includes('INSERT INTO public.checkout_quotes'))writes++;
  return {rows,rowCount:rows.length};
 }};
 const server=createApp(pool).listen(0,'127.0.0.1');if(!server.listening)await once(server,'listening');
 try{
  const r=await fetch('http://127.0.0.1:'+server.address().port+'/api/v1/checkout/quote',{method:'POST',headers:{'content-type':'application/json',authorization:'Bearer '+'b'.repeat(48)},body:JSON.stringify({branchId:'branch',items:[{productId:'incomplete',qty:1}]})});
  assert.equal(r.status,409);assert.equal((await r.json()).error.code,'PRODUCT_PROFILE_INCOMPLETE');assert.equal(writes,0);
 }finally{await new Promise(r=>server.close(r));}
});

test('stale CMS draft version is rejected without an update or audit',async()=>{
 let writes=0;
 const pool={query:async sql=>{
  let rows=[];
  if(sql.includes('FROM public.staff_sessions'))rows=[{id:'staff',is_owner:true,session_id:'s'}];
  else if(sql.includes('FROM public.cms_revisions'))rows=[{id:'1',branch_id:'branch',status:'draft',version:2,content_json:{}}];
  if(sql.startsWith('UPDATE')||sql.startsWith('INSERT'))writes++;
  return {rows,rowCount:rows.length};
 },connect:async()=>({query:(...args)=>pool.query(...args),release(){}})};
 const server=createApp(pool).listen(0,'127.0.0.1');if(!server.listening)await once(server,'listening');
 try{
  const r=await fetch('http://127.0.0.1:'+server.address().port+'/api/v1/admin/cms/revisions/1/save',{method:'POST',headers:{'content-type':'application/json',authorization:'Bearer '+'a'.repeat(64)},body:JSON.stringify({branch_id:'branch',reason:'Test version',expectedVersion:1,contentJson:{heroTitle:'Không ghi đè'}})});
  assert.equal(r.status,409);assert.equal((await r.json()).error.code,'VERSION_CONFLICT');assert.equal(writes,0);
 }finally{await new Promise(r=>server.close(r));}
});

test('profile revision invalidates quote fingerprint even when price and unit text stay unchanged',async()=>{
 let revision='1';
 const pool={query:async sql=>{
  let rows=[];
  if(sql.includes('public.customer_sessions'))rows=[{id:'buyer',customer_id:null}];
  else if(sql.includes('FROM public.branches'))rows=[{id:'branch',accepting_new_orders:true}];
  else if(sql.includes('FROM public.products p'))rows=[{id:'sku',sku_code:'TEST',name:'Test',category_id:'cat',unit_label:'64 miếng',product_group_id:'group',variant_label:'M',variant_attributes:{size:'M'},price_version:revision,unit_price_vnd:24000,active:true,is_selling:true,online_available_qty:8,substitution_policy:'explicit_customer_approval_only'}];
  else if(sql.includes('FROM public.delivery_zones'))rows=[{id:'zone',base_fee_vnd:0,free_ship_threshold_vnd:0,min_order_vnd:0}];
  else if(sql.includes('INSERT INTO public.checkout_quotes'))rows=[{expires_at:'2030-01-01T00:00:00Z'}];
  return {rows,rowCount:rows.length};
 }};
 const server=createApp(pool).listen(0,'127.0.0.1');if(!server.listening)await once(server,'listening');
 try{
  const quote=async()=>{const r=await fetch('http://127.0.0.1:'+server.address().port+'/api/v1/checkout/quote',{method:'POST',headers:{'content-type':'application/json',authorization:'Bearer '+'b'.repeat(48)},body:JSON.stringify({branchId:'branch',items:[{productId:'sku',qty:1}],deliveryArea:'Test'})});assert.equal(r.status,200);return r.json();};
  const first=await quote();revision='2';const second=await quote();assert.equal(first.total,second.total);assert.notEqual(first.fingerprint,second.fingerprint);
 }finally{await new Promise(r=>server.close(r));}
});

test('CMS revision read applies all eight staff roles at the branch boundary',async()=>{
 let role='owner';
 const pool={query:async sql=>{
  let rows=[];
  if(sql.includes('FROM public.staff_sessions'))rows=[{id:'staff',is_owner:role==='owner',session_id:'s'}];
  else if(sql.includes('FROM public.staff_branch_roles'))rows=[{branch_id:'branch',role}];
  else if(sql.includes('FROM public.cms_revisions'))rows=[{id:'1',branch_id:'branch',version:1,content_json:{}}];
  return {rows,rowCount:rows.length};
 }};
 const server=createApp(pool).listen(0,'127.0.0.1');if(!server.listening)await once(server,'listening');
 try{for(role of ['owner','branch_manager','picker','warehouse','shipper','cskh','accountant','content_editor']){
  const r=await fetch('http://127.0.0.1:'+server.address().port+'/api/v1/admin/cms/revisions/1?branch_id=branch',{headers:{authorization:'Bearer '+'a'.repeat(64)}});
  assert.equal(r.status,['owner','branch_manager','content_editor'].includes(role)?200:403,role);
 }}finally{await new Promise(r=>server.close(r));}
});

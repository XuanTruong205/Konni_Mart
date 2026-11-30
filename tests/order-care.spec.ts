import {test,expect,type APIRequestContext,type Page} from '@playwright/test';

// The suite shares one isolated SQLite server. Restore the two inventory rows touched here.
let restoreProducts:Record<string,unknown>[]=[];
let staffHeaders:{Authorization:string};
test.beforeEach(async({request})=>{
  const login=await request.post('/api/admin/login',{data:{email:'admin@gmail.com',password:'123456'}});
  staffHeaders={Authorization:'Bearer '+(await login.json()).token};
  const catalog=await(await request.get('/api/catalog')).json();
  restoreProducts=catalog.products.filter((p:{id:string})=>['tomato','carrot'].includes(p.id));
  for(const p of restoreProducts)expect((await request.put('/api/admin/products/'+p.id,{headers:staffHeaders,data:{...p,stock:50}})).ok()).toBe(true);
});
test.afterEach(async({request})=>{
  for(const p of restoreProducts)expect((await request.put('/api/admin/products/'+p.id,{headers:staffHeaders,data:p})).ok()).toBe(true);
});
async function setup(request:APIRequestContext,page:Page){
  const {token}=await (await request.post('/api/sessions')).json();
  const customer={Authorization:'Bearer '+token};
  const login=await request.post('/api/admin/login',{data:{email:'admin@gmail.com',password:'123456'}});
  const admin={Authorization:'Bearer '+(await login.json()).token};
  const create=await request.post('/api/orders',{headers:{...customer,'Idempotency-Key':crypto.randomUUID()},
    data:{items:[{productId:'tomato',quantity:3}],customer:{name:'Khách kiểm thử',phone:'0912345678',address:'12 Nguyễn Huệ, TP Hồ Chí Minh'},paymentMethod:'cod'}});
  expect(create.status()).toBe(201);
  const order=await create.json();
  await page.addInitScript(t=>localStorage.setItem('vn-session',JSON.stringify(t)),token);
  await page.setViewportSize({width:390,height:844});
  async function status(value:string){
    return request.patch('/api/admin/orders/'+order.id+'/status',{headers:admin,data:{status:value}});
  }
  async function open(){await page.goto('/#/orders');await page.getByRole('button',{name:'Chi tiết đơn hàng'}).click();}
  return {order,admin,customer,status,open,path:'/api/orders/'+order.id};
}

test('lost ticket response recovers the same ticket and the shopper sees and answers the store response',async({page,request})=>{
  const {path,admin,open,order}=await setup(request,page);
  await open();await page.getByRole('button',{name:'Báo vấn đề'}).click();
  await page.route('**'+path+'/tickets',async route=>{await route.fetch();await route.abort();},{times:1});
  await page.getByRole('button',{name:'Gửi yêu cầu'}).click();
  await expect(page.getByText('Thiếu món · 1 × Cà chua Đà Lạt')).toBeVisible();
  const rows=(await(await request.get('/api/admin/tickets',{headers:admin})).json()).filter((r:{order_id:string})=>r.order_id===order.id);
  expect(rows).toHaveLength(1);
  await request.patch('/api/admin/tickets/'+rows[0].id,{headers:admin,data:{status:'in_progress',resolution:'Bạn xác nhận giúp số lượng nhé.'}});
  await page.getByRole('button',{name:'Cập nhật hỗ trợ'}).click();
  await expect(page.getByText(/Bạn xác nhận giúp số lượng nhé/)).toBeVisible();
  await page.getByRole('button',{name:'Bổ sung thông tin'}).click();
  await page.getByLabel('Nội dung yêu cầu').fill('Tôi thiếu một phần.');
  await page.getByRole('button',{name:'Gửi yêu cầu'}).click();
  await expect(page.getByText(/Khách bổ sung: Tôi thiếu một phần/)).toBeVisible();
  const stranger=(await(await request.post('/api/sessions')).json()).token;
  expect((await request.get(path+'/support',{headers:{Authorization:'Bearer '+stranger}})).status()).toBe(404);
});

test('partial refund honours purchased quantity and idempotency; approved status reaches customer',async({page,request})=>{
  const {path,admin,customer,status,open}=await setup(request,page);
  for(const state of ['confirmed','shipping','completed'])expect((await status(state)).ok()).toBe(true);
  await open();await page.getByRole('button',{name:'Báo vấn đề'}).click();
  await page.getByLabel('Bạn cần hỗ trợ gì?').selectOption('refund');
  await page.getByLabel('Nội dung yêu cầu').fill('Một phần bị hỏng.');
  await page.getByRole('button',{name:'Gửi yêu cầu'}).click();
  await expect(page.getByText(/Số tiền trên phiếu: 28.000/)).toBeVisible();
  const data=await(await request.get(path+'/support',{headers:customer})).json();
  const ret=data.returns[0], body={productId:'tomato',quantity:1,type:'refund',note:'Một phần bị hỏng.'};
  expect((await request.post(path+'/returns',{headers:{...customer,'Idempotency-Key':ret.request_key},data:body})).status()).toBe(200);
  expect((await request.post(path+'/returns',{headers:{...customer,'Idempotency-Key':crypto.randomUUID()},data:{...body,quantity:3}})).status()).toBe(409);
  expect((await request.post('/api/admin/returns/bulk-review',{headers:admin,data:{returnIds:[ret.id],decision:'approved'}})).ok()).toBe(true);
  await page.getByRole('button',{name:'Cập nhật hỗ trợ'}).click();
  await expect(page.getByText('Yêu cầu hoàn tiền · Đã duyệt')).toBeVisible();
  expect((await request.post('/api/admin/returns/'+ret.id+'/complete',{headers:admin,data:{reference:'Biên nhận kiểm thử'}})).status()).toBe(200);
  await page.getByRole('button',{name:'Cập nhật hỗ trợ'}).click();
  await expect(page.getByText('Yêu cầu hoàn tiền · Đã hoàn tiền')).toBeVisible();
});

test('picking substitution requires consent and only changes inventory and COD once',async({page,request})=>{
  const {order,path,admin,customer,status,open}=await setup(request,page);
  expect((await status('confirmed')).ok()).toBe(true);
  const post=()=>request.post('/api/admin/orders/'+order.id+'/substitutions',{headers:admin,data:{sourceId:'tomato',targetId:'carrot'}});
  const offered=await post();expect(offered.status()).toBe(201);const offer=await offered.json();
  expect((await status('shipping')).status()).toBe(409);
  const catalog=async()=> (await(await request.get('/api/catalog')).json()).products.find((p:{id:string})=>p.id==='carrot');
  const before=await catalog();await open();
  await page.getByRole('button',{name:/Đồng ý ·/}).click();
  await expect(page.getByText('Đề nghị thay món · Đã đồng ý')).toBeVisible();
  const decide=(decision:string)=>request.post(path+'/substitutions/'+offer.id,{headers:customer,data:{decision}});
  expect((await decide('accepted')).status()).toBe(200);expect((await decide('declined')).status()).toBe(409);
  expect((await catalog()).stock).toBe(before.stock-3);
  const changed=await(await request.get(path,{headers:customer})).json();
  expect(changed.total).toBe(order.shipping+3*before.price);expect(changed.items[0].productId).toBe('carrot');
  expect((await status('shipping')).ok()).toBe(true);
});

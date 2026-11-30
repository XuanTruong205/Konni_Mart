import {test,expect,type APIRequestContext,type Page} from '@playwright/test';

// Real delivery endpoints and real SQLite transactions. No fabricated API replies.
const address='12 Nguyễn Huệ, Quận 1, TP Hồ Chí Minh';
let admin='';let date='';let slotId='';
type Settings={enabled:boolean;areas:{id:string;name:string;active:boolean;fee:number;freeAbove:number|null;addresses:{id:string;label:string;aliases:string[];active:boolean}[];slots:{id:string;startsAt:string;endsAt:string;cutoffAt:string;capacity:number;surcharge:number;active:boolean}[]}[]};
async function current(request:APIRequestContext){const response=await request.get('/api/admin/delivery/settings',{headers:{Authorization:`Bearer ${admin}`}});expect(response.ok()).toBeTruthy();return response.json();}
async function save(request:APIRequestContext,settings:Settings){const old=await current(request);const response=await request.put('/api/admin/delivery/settings',{headers:{Authorization:`Bearer ${admin}`},data:{expectedRevision:old.revision,settings}});expect(response.ok(),await response.text()).toBeTruthy();}
test.beforeEach(async({request})=>{
  const login=await request.post('/api/admin/login',{data:{email:'admin@gmail.com',password:'123456'}});expect(login.ok()).toBeTruthy();admin=(await login.json()).token;
  date=new Date(Date.now()+86400000).toLocaleDateString('en-CA',{timeZone:'Asia/Ho_Chi_Minh'});slotId=`slot-${crypto.randomUUID()}`;
  await save(request,{enabled:true,areas:[{id:'integration-q1',name:'Quận 1',active:true,fee:27000,freeAbove:null,addresses:[{id:'integration-address',label:address,aliases:[],active:true}],slots:[{id:slotId,startsAt:`${date}T18:00:00+07:00`,endsAt:`${date}T20:00:00+07:00`,cutoffAt:`${date}T16:00:00+07:00`,capacity:1,surcharge:3000,active:true}]}]});
});
test.afterEach(async({request})=>{if(admin)await save(request,{enabled:false,areas:[]});});
async function checkout(page:Page,request:APIRequestContext){
  const session=await(await request.post('/api/sessions')).json();await page.addInitScript(token=>{localStorage.setItem('vn-session',JSON.stringify(token));localStorage.setItem('vn-cart',JSON.stringify([{productId:'tomato',quantity:1}]));},session.token);
  await page.goto('/#/cart');await expect(page.locator('.order-summary')).toContainText('Tính ở bước nhận hàng');await page.getByRole('button',{name:'Tiến hành đặt hàng'}).click();
  await page.getByLabel('Họ và tên',{exact:true}).fill('Khách API thật');await page.getByLabel('Số điện thoại',{exact:true}).fill('0912345678');await page.getByLabel('Địa chỉ nhận hàng',{exact:true}).fill(address);await page.getByLabel('Khu vực giao hàng',{exact:true}).selectOption('integration-q1');await page.getByRole('button',{name:'Kiểm tra địa chỉ',exact:true}).click();await page.getByRole('button',{name:'Sử dụng địa chỉ này'}).click();await page.getByLabel('Ngày giao hàng',{exact:true}).fill(date);await page.getByLabel('Khung giờ giao hàng',{exact:true}).selectOption(slotId);await expect(page.getByRole('button',{name:'Xác nhận đặt hàng'})).toBeEnabled();
  await expect(page.locator('.checkout-form .summary-row').filter({hasText:'Giao hàng'})).toContainText('30.000');return session.token as string;
}
test('mobile orders reserve a real slot, persist the delivery snapshot and release it once on cancellation',async({page,request})=>{
  await page.setViewportSize({width:390,height:844});const token=await checkout(page,request);
  const response=page.waitForResponse(r=>r.url().endsWith('/api/orders')&&r.request().method()==='POST');await page.getByRole('button',{name:'Xác nhận đặt hàng'}).click();const order=await(await response).json();expect(order.delivery).toMatchObject({areaId:'integration-q1',slotId,areaName:'Quận 1',address,verificationMethod:'store-address-list'});expect(order.shipping).toBe(30000);
  const slots=()=>request.get(`/api/delivery/slots?areaId=integration-q1&date=${date}`,{headers:{Authorization:`Bearer ${token}`}}).then(r=>r.json());expect((await slots()).slots[0].available).toBe(false);
  await page.getByRole('button',{name:'Xem đơn hàng',exact:true}).click();await page.getByRole('button',{name:'Chi tiết đơn hàng',exact:true}).click();await expect(page.getByRole('heading',{name:'Khung giờ đã chọn',exact:true})).toBeVisible();await page.getByRole('button',{name:'Hủy đơn hàng',exact:true}).click();await page.getByRole('button',{name:'Xác nhận hủy đơn',exact:true}).click();await expect(page.getByRole('dialog').locator('.status')).toHaveText('Đã hủy');expect((await slots()).slots[0].available).toBe(true);
  const repeat=await request.post(`/api/orders/${order.id}/cancel`,{headers:{Authorization:`Bearer ${token}`},data:{reason:''}});expect(repeat.ok()).toBeTruthy();expect((await slots()).slots[0].available).toBe(true);
});
test('real Admin fee changes require a fresh quote and explicit customer acceptance',async({page,request})=>{
  await checkout(page,request);const old=await current(request);old.settings.areas[0].fee=42000;await save(request,old.settings);
  await page.getByRole('button',{name:'Xác nhận đặt hàng'}).click();await expect(page.getByText('Báo giá vừa thay đổi.',{exact:false})).toBeVisible();await expect(page.locator('.checkout-form .summary-row').filter({hasText:'Giao hàng'})).toContainText('45.000');await expect(page.getByRole('button',{name:'Xác nhận đặt hàng'})).toBeDisabled();await page.getByRole('button',{name:'Chấp nhận giá mới',exact:true}).click();
  await page.getByRole('button',{name:'Xác nhận đặt hàng'}).click();await expect(page.getByRole('heading',{name:'Đã nhận đơn hàng',exact:true})).toBeVisible();
});
test('lost real order response recovers after reload without consuming another slot or creating another order',async({page,request})=>{
  const token=await checkout(page,request);let committed='';let posts=0;
  await page.route('**/api/orders',async route=>{if(route.request().method()!=='POST')return route.continue();posts++;const result=await route.fetch();expect(result.status()).toBe(201);committed=(await result.json()).id;await route.abort();});
  await page.getByRole('button',{name:'Xác nhận đặt hàng'}).click();await expect(page.getByRole('heading',{name:'Kiểm tra kết quả đặt hàng',exact:true})).toBeVisible();await page.reload();await expect(page.getByRole('heading',{name:'Đã nhận đơn hàng',exact:true})).toBeVisible();
  const orders=await(await request.get('/api/orders',{headers:{Authorization:`Bearer ${token}`}})).json();expect(orders).toHaveLength(1);expect(orders[0].id).toBe(committed);expect(orders[0].delivery.slotId).toBe(slotId);expect(posts).toBe(1);expect(await page.evaluate(()=>localStorage.getItem('vn-pending-order'))).toBe(null);
});

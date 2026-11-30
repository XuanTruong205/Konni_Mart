import {test,expect,type Page} from '@playwright/test';

// Contract fixtures only. The production server does not yet advertise delivery v1.
async function deliveryFixture(page:Page,options:{ambiguous?:boolean;verificationMs?:number}={}){
  const state={shipping:27000,posts:0,reject:'',quotes:0,quoteMs:60000,unavailable:false,lastBody:null as Record<string,unknown>|null};
  await page.addInitScript(()=>localStorage.setItem('vn-cart',JSON.stringify([{productId:'tomato',quantity:1}])));
  await page.route('**/api/catalog',async route=>{const response=await route.fetch();const data=await response.json();await route.fulfill({response,json:{...data,delivery:{...data.delivery,contractVersion:1}}});});
  await page.route('**/api/delivery/areas',route=>route.fulfill({json:{revision:'areas-1',areas:[{id:'q1',name:'Quận 1',active:true},{id:'q2',name:'Khu đã đóng',active:false}]}}));
  await page.route('**/api/delivery/verify-address',route=>{const body=route.request().postDataJSON();return route.fulfill({json:options.ambiguous&&!body.candidateId?{status:'ambiguous',candidates:[{id:'address-1',label:'12 Nguyễn Huệ, Quận 1, TP Hồ Chí Minh'}]}:{status:'verified',verificationId:'verify-1',areaId:'q1',address:'12 Nguyễn Huệ, Quận 1, TP Hồ Chí Minh',expiresAt:new Date(Date.now()+(options.verificationMs||3600000)).toISOString()}});});
  await page.route('**/api/delivery/slots?*',route=>{const date=new URL(route.request().url()).searchParams.get('date');return route.fulfill({json:{revision:'slots-1',slots:[{id:'slot-1',startsAt:`${date}T23:50:00+07:00`,endsAt:`${date}T23:59:00+07:00`,cutoffAt:`${date}T23:49:00+07:00`,available:!state.unavailable}]}});});
  await page.route('**/api/checkout/quote',async route=>{
    const body=route.request().postDataJSON();
    if(!body.delivery){await route.continue();return;}
    const response=await route.fetch({postData:{items:body.items,coupon:body.coupon}});const base=await response.json();state.quotes++;
    await route.fulfill({response,json:{...base,shipping:state.shipping,total:base.subtotal-base.discount+state.shipping,fingerprint:`delivery-price-${state.shipping}`,expiresAt:new Date(Date.now()+state.quoteMs).toISOString(),delivery:body.delivery}});
  });
  await page.route('**/api/orders',async route=>{
    if(route.request().method()!=='POST'){await route.continue();return;}
    state.posts++;state.lastBody=route.request().postDataJSON();
    if(state.reject){await route.fulfill({status:409,json:{error:state.reject==='QUOTE_CHANGED'?'Phí giao vừa thay đổi':'Khung giờ vừa hết chỗ',code:state.reject}});return;}
    // An unknown result must retain the exact delivery request for recovery.
    await route.abort();
  });
  await page.goto('/#/cart');await page.getByRole('button',{name:'Tiến hành đặt hàng'}).click();
  await page.getByLabel('Họ và tên',{exact:true}).fill('Khách giao theo giờ');await page.getByLabel('Số điện thoại',{exact:true}).fill('0912345678');await page.getByLabel('Địa chỉ nhận hàng',{exact:true}).fill('12 Nguyễn Huệ, Quận 1, TP Hồ Chí Minh');
  await page.getByLabel('Khu vực giao hàng',{exact:true}).selectOption('q1');
  // The tests select an explicit future date to avoid local midnight boundaries.
  return state;
}
async function verifyAndSelect(page:Page,ambiguous=false,ready=true){
  await page.getByRole('button',{name:'Kiểm tra địa chỉ',exact:true}).click();
  if(ambiguous)await page.getByRole('button',{name:'12 Nguyễn Huệ, Quận 1, TP Hồ Chí Minh',exact:true}).click();
  await page.getByRole('button',{name:'Sử dụng địa chỉ này'}).click();
  await page.getByLabel('Ngày giao hàng',{exact:true}).fill('2099-12-01');
  await page.getByLabel('Khung giờ giao hàng',{exact:true}).selectOption('slot-1');
  if(ready)await expect(page.getByRole('button',{name:'Xác nhận đặt hàng'})).toBeEnabled();
}
test('mobile delivery resolves ambiguity and retains exact delivery payload after an unknown order result',async({page})=>{
  await page.setViewportSize({width:390,height:844});const state=await deliveryFixture(page,{ambiguous:true});
  await verifyAndSelect(page,true);await expect(page.locator('.checkout-form .summary-row').filter({hasText:'Giao hàng'})).toContainText('27.000');
  await page.screenshot({path:'test-results/delivery-mobile.png',fullPage:true});
  await page.getByRole('button',{name:'Xác nhận đặt hàng'}).click();await expect(page.getByRole('heading',{name:'Kiểm tra kết quả đặt hàng',exact:true})).toBeVisible();
  expect(state.posts).toBe(1);expect(state.lastBody?.delivery).toMatchObject({areaId:'q1',slotId:'slot-1',verificationId:'verify-1'});
  const pending=await page.evaluate(()=>JSON.parse(localStorage.getItem('vn-pending-order')||'null'));expect(pending.delivery).toEqual(state.lastBody?.delivery);
  await page.reload();await expect(page.getByRole('heading',{name:'Kiểm tra kết quả đặt hàng',exact:true})).toBeVisible();expect(state.posts).toBe(1);
});
test('editing the address invalidates selection and a slow old quote cannot enable ordering',async({page})=>{
  const state=await deliveryFixture(page);
  let release!:()=>void;const gate=new Promise<void>(resolve=>{release=resolve;});let started!:()=>void;const requested=new Promise<void>(resolve=>{started=resolve;});
  await page.route('**/api/checkout/quote',async route=>{const body=route.request().postDataJSON();if(!body.delivery)return route.fallback();started();await gate;await route.fulfill({json:{items:[],subtotal:29000,discount:0,shipping:1,total:29001,coupon:'',fingerprint:'stale-price',expiresAt:new Date(Date.now()+60000).toISOString(),delivery:body.delivery}});});
  await verifyAndSelect(page,false,false);
  await requested;await page.getByLabel('Địa chỉ nhận hàng',{exact:true}).fill('45 Địa chỉ khác, Quận 1, TP Hồ Chí Minh');release();
  await expect(page.getByRole('button',{name:'Xác nhận đặt hàng'})).toBeDisabled();await expect(page.getByText('Đã xác minh:',{exact:false})).toHaveCount(0);expect(state.posts).toBe(0);
});
test('server slot rejection clears the slot while preserving recipient information',async({page})=>{
  const state=await deliveryFixture(page);await verifyAndSelect(page);state.reject='SLOT_UNAVAILABLE';state.unavailable=true;
  await page.getByRole('button',{name:'Xác nhận đặt hàng'}).click();await expect(page.getByText('Khung giờ vừa hết chỗ',{exact:true})).toBeVisible();
  await expect(page.getByLabel('Họ và tên',{exact:true})).toHaveValue('Khách giao theo giờ');await expect(page.getByLabel('Khung giờ giao hàng',{exact:true})).toHaveValue('');await expect(page.getByRole('button',{name:'Xác nhận đặt hàng'})).toBeDisabled();expect(state.posts).toBe(1);
});
test('changed delivery fee requires acceptance of a fresh server quote',async({page})=>{
  const state=await deliveryFixture(page);await verifyAndSelect(page);state.reject='QUOTE_CHANGED';state.shipping=42000;
  await page.getByRole('button',{name:'Xác nhận đặt hàng'}).click();await expect(page.getByText('Báo giá vừa thay đổi.',{exact:false})).toBeVisible();await expect(page.locator('.checkout-form .summary-row').filter({hasText:'Giao hàng'})).toContainText('42.000');await expect(page.getByRole('button',{name:'Xác nhận đặt hàng'})).toBeDisabled();
  await page.getByRole('button',{name:'Chấp nhận giá mới',exact:true}).click();await expect(page.getByRole('button',{name:'Xác nhận đặt hàng'})).toBeEnabled();expect(state.posts).toBe(1);
});
test('expired address verification blocks checkout without deleting the address',async({page})=>{
  await page.clock.install();await deliveryFixture(page,{verificationMs:15000});await verifyAndSelect(page);await page.clock.fastForward(20000);await expect(page.getByText('Xác minh địa chỉ đã hết hạn.',{exact:false})).toBeVisible();await expect(page.getByRole('button',{name:'Xác nhận đặt hàng'})).toBeDisabled();await expect(page.getByLabel('Địa chỉ nhận hàng',{exact:true})).toHaveValue('12 Nguyễn Huệ, Quận 1, TP Hồ Chí Minh');
});
test('an unknown delivery contract blocks checkout instead of silently using old fees',async({page})=>{
  await page.addInitScript(()=>localStorage.setItem('vn-cart',JSON.stringify([{productId:'tomato',quantity:1}])));await page.route('**/api/catalog',async route=>{const response=await route.fetch();const data=await response.json();await route.fulfill({response,json:{...data,delivery:{...data.delivery,contractVersion:99}}});});await page.goto('/#/cart');await expect(page.getByText('Dịch vụ giao hàng cần được cập nhật. Vui lòng thử lại sau.',{exact:true})).toBeVisible();await expect(page.getByRole('button',{name:'Tiến hành đặt hàng'})).toBeDisabled();
});

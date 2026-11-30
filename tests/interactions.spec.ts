import { test, expect, type Page } from '@playwright/test';
let adminKey='';
test.beforeAll(async({request})=>{const r=await request.post('/api/admin/login',{data:{email:'admin@gmail.com',password:'123456'}});expect(r.ok()).toBe(true);adminKey=(await r.json()).token;});
async function findTomato(page:Page){await page.goto('/#/catalog');await page.getByRole('combobox',{name:'Tìm sản phẩm'}).fill('ca chua');await expect(page.locator('.product-card')).toHaveCount(1);}
async function addTomato(page:Page){await findTomato(page);await page.getByRole('button',{name:'Thêm Cà chua Đà Lạt vào giỏ'}).click();}
async function checkout(page:Page){await addTomato(page);await page.getByRole('button',{name:'Xem giỏ',exact:true}).first().click();await page.getByRole('button',{name:'Tiến hành đặt hàng'}).click();await page.getByLabel('Họ và tên',{exact:true}).fill('Người thử tương tác');await page.getByLabel('Số điện thoại',{exact:true}).fill('0912345678');await page.getByLabel('Địa chỉ nhận hàng',{exact:true}).fill('12 Đường thử nghiệm, Phường Sài Gòn');}

test('add feedback, undo, navigation memory and clear-cart confirmation',async({page})=>{
  await page.setViewportSize({width:390,height:844});await addTomato(page);
  await expect(page.getByRole('status')).toContainText('Đã thêm Cà chua');await expect(page.locator('.quick-cart')).toContainText('1 sản phẩm');
  await page.locator('.quick-cart').click();await expect(page).toHaveURL(/#\/cart/);
  await page.getByRole('button',{name:'Xóa Cà chua Đà Lạt',exact:true}).click();await expect(page.getByRole('heading',{name:'Giỏ hàng đang chờ món ngon'})).toBeVisible();
  await page.getByRole('button',{name:'Hoàn tác',exact:true}).click();await expect(page.locator('.cart-line')).toHaveCount(1);
  await page.getByRole('button',{name:'Xóa toàn bộ giỏ',exact:true}).click();await expect(page.getByRole('dialog')).toBeVisible();await page.getByRole('button',{name:'Giữ giỏ hàng'}).click();await expect(page.locator('.cart-line')).toHaveCount(1);
  await page.locator('.bottom-nav').getByRole('button',{name:'Danh mục'}).click();await expect(page.getByRole('combobox',{name:'Tìm sản phẩm'})).toHaveValue('ca chua');
  await expect(page.locator('.product-card')).toHaveCount(1);await page.getByRole('button',{name:'Xem Cà chua Đà Lạt',exact:true}).click();await page.goBack();await expect(page.getByRole('dialog')).toHaveCount(0);await expect(page.locator('.product-card')).toHaveCount(1);
});

test('checkout validates inline, keeps draft and blocks offline submit',async({page,context})=>{
  await checkout(page);await page.getByLabel('Số điện thoại',{exact:true}).fill('123');await page.getByRole('button',{name:'Xác nhận đặt hàng',exact:true}).click();
  await expect(page.getByText('Nhập số điện thoại Việt Nam gồm 10 chữ số.')).toBeVisible();await expect(page.getByLabel('Số điện thoại',{exact:true})).toBeFocused();
  await page.getByRole('button',{name:'Đóng',exact:true}).click();await page.getByRole('button',{name:'Tiến hành đặt hàng'}).click();await expect(page.getByLabel('Họ và tên',{exact:true})).toHaveValue('Người thử tương tác');
  await context.setOffline(true);await expect(page.getByRole('dialog').getByRole('button',{name:'Chờ kết nối mạng',exact:true})).toBeDisabled();await context.setOffline(false);
  await page.reload();await page.getByRole('button',{name:'Tiến hành đặt hàng'}).click();await expect(page.getByLabel('Số điện thoại',{exact:true})).toHaveValue('123');
});

test('cart requires explicit acceptance for changed prices and stock corrections',async({page,request})=>{
  const catalog=await (await request.get('/api/catalog')).json();
  const product={...catalog.products[0],id:'stock-review-item',name:'Sản phẩm kiểm tra tồn',price:12000,originalPrice:15000,stock:2};
  await request.put('/api/admin/products/stock-review-item',{headers:{Authorization:`Bearer ${adminKey}`},data:product});
  await page.addInitScript(()=>{localStorage.setItem('vn-cart',JSON.stringify([{productId:'stock-review-item',quantity:5}]));localStorage.setItem('vn-cart-prices',JSON.stringify({'stock-review-item':10000}));});
  await page.goto('/#/cart');await expect(page.getByText('Giá sản phẩm đã thay đổi',{exact:true})).toBeVisible();await expect(page.getByRole('button',{name:'Tiến hành đặt hàng'})).toBeDisabled();
  await page.getByRole('button',{name:'Cập nhật còn 2 phần'}).click();await expect(page.getByText('Giá sản phẩm đã thay đổi',{exact:true})).toBeVisible();
  await page.getByRole('button',{name:'Chấp nhận giá mới',exact:true}).click();await expect(page.getByRole('button',{name:'Tiến hành đặt hàng'})).toBeEnabled();
  await page.getByRole('textbox',{name:'Mã ưu đãi'}).fill('VUON10');await page.getByRole('button',{name:'Áp dụng',exact:true}).click();await expect(page.getByRole('alert')).toContainText('Cần mua thêm');await expect(page.locator('.coupon-applied')).toHaveCount(0);
});

test('lost POST response is recovered after reload without creating another order',async({page})=>{
  await checkout(page);
  let orderId='';let requestKey='';
  await page.route('**/api/orders',async route=>{
    if(route.request().method()!=='POST'){await route.continue();return;}
    requestKey=route.request().headers()['idempotency-key'];
    const response=await route.fetch();orderId=(await response.json()).id;
    await route.abort('connectionfailed');
  },{times:1});
  await page.getByRole('button',{name:'Xác nhận đặt hàng',exact:true}).click();await expect(page.getByRole('heading',{name:'Kiểm tra kết quả đặt hàng'})).toBeVisible();
  await expect.poll(()=>orderId).not.toBe('');await expect.poll(()=>page.evaluate(()=>!!localStorage.getItem('vn-pending-order'))).toBe(true);
  await page.reload();await expect(page.getByRole('heading',{name:'Đã nhận đơn hàng',exact:true})).toBeVisible();
  await page.getByRole('button',{name:'Xem đơn hàng',exact:true}).click();await expect(page.locator('.order-card')).toHaveCount(1);await expect(page.locator('.order-card')).toContainText(orderId);
  expect(await page.evaluate(()=>localStorage.getItem('vn-pending-order'))).toBe(null);expect(requestKey).toBeTruthy();
  await page.goto('/#/cart');await expect(page.getByRole('heading',{name:'Giỏ hàng đang chờ món ngon'})).toBeVisible();
});

test('pending order can be cancelled and purchased again at current prices',async({page})=>{
  await checkout(page);await page.getByRole('button',{name:'Xác nhận đặt hàng',exact:true}).click();await page.getByRole('button',{name:'Xem đơn hàng',exact:true}).click();await page.getByRole('button',{name:'Chi tiết đơn hàng',exact:true}).click();
  await page.getByRole('button',{name:'Hủy đơn hàng',exact:true}).click();await page.getByRole('textbox',{name:'Lý do (không bắt buộc)'}).fill('Đổi giờ nhận');await page.getByRole('button',{name:'Xác nhận hủy đơn',exact:true}).click();
  await expect(page.getByRole('dialog').locator('.status')).toHaveText('Đã hủy');await expect(page.getByRole('dialog')).toContainText('Đổi giờ nhận');
  await page.getByRole('button',{name:'Mua lại các món'}).click();await page.getByRole('button',{name:'Thêm các món đã chọn vào giỏ'}).click();await expect(page).toHaveURL(/#\/cart/);await expect(page.locator('.cart-line')).toHaveCount(1);
});

test('price changes during confirmation require another explicit confirmation',async({page,request})=>{
  await checkout(page);
  const catalog=await (await request.get('/api/catalog')).json();const original=catalog.products.find((p:{id:string})=>p.id==='tomato');
  try{
    await page.route('**/api/orders',async route=>{
      if(route.request().method()!=='POST'){await route.continue();return;}
      await request.put(`/api/admin/products/${original.id}`,{headers:{Authorization:`Bearer ${adminKey}`},data:{...original,price:original.price+1000}});
      await route.continue();
    },{times:1});
    await page.getByRole('button',{name:'Xác nhận đặt hàng',exact:true}).click();
    await expect(page.getByRole('alert')).toContainText('Giá hoặc thông tin đơn hàng đã thay đổi');
    await expect(page.getByRole('dialog').locator('.summary-total')).toContainText('54.000');
    await page.getByRole('button',{name:'Xác nhận đặt hàng',exact:true}).click();await expect(page.getByRole('heading',{name:'Đã nhận đơn hàng',exact:true})).toBeVisible();
  }finally{const fresh=await (await request.get('/api/catalog')).json();const current=fresh.products.find((p:{id:string})=>p.id==='tomato');await request.put('/api/admin/products/tomato',{headers:{Authorization:`Bearer ${adminKey}`},data:{...current,price:original.price}});}
});

test('admin authenticates, edits products, fulfills orders and shows an audit trail',async({page,request})=>{
  await page.goto('/#/admin');await page.getByLabel('Email quản trị',{exact:true}).fill('admin@gmail.com');await page.getByLabel('Mật khẩu',{exact:true}).fill('123456');await page.getByRole('button',{name:'Đăng nhập',exact:true}).click();await expect(page.getByRole('button',{name:'Đăng xuất',exact:true})).toBeVisible();
  await page.getByRole('button',{name:'Sản phẩm',exact:true}).click();await page.getByRole('button',{name:'Thêm sản phẩm mới'}).click();
  const dialog=page.getByRole('dialog');await dialog.getByLabel('Mã sản phẩm',{exact:true}).fill('e2e-new-item');await dialog.getByLabel('Tên sản phẩm',{exact:true}).fill('Món thử quản trị');await dialog.getByLabel('Mô tả',{exact:true}).fill('Món thử để kiểm tra thao tác quản trị.');await dialog.getByLabel('Tồn kho',{exact:true}).fill('5');await dialog.getByRole('button',{name:'Lưu sản phẩm'}).click();
  await expect(page.locator('.admin-products')).toContainText('Món thử quản trị');await page.getByRole('button',{name:'Nhật ký thao tác'}).click();await expect(page.locator('.audit-list')).toContainText('product.saved · e2e-new-item');
  const session=await (await request.post('/api/sessions')).json();const created=await (await request.post('/api/orders',{headers:{Authorization:`Bearer ${session.token}`,'Idempotency-Key':'admin-e2e-order-00001'},data:{items:[{productId:'e2e-new-item',quantity:1}],customer:{name:'Khách thử admin',phone:'0912345678',address:'12 Đường thử, Phường Sài Gòn',note:''},coupon:'',paymentMethod:'cod'}})).json();
  await page.getByRole('button',{name:'Làm mới dữ liệu'}).click();await page.getByRole('button',{name:'Đơn hàng',exact:true}).click();
  for(const action of ['Xác nhận đơn','Bắt đầu giao','Xác nhận đã giao']){const card=page.locator('.order-card').filter({hasText:created.id});await card.getByRole('button',{name:action,exact:true}).click();await page.getByRole('button',{name:'Xác nhận thay đổi',exact:true}).click();await expect(page.getByRole('dialog')).toHaveCount(0);}
  await expect(page.locator('.order-card').filter({hasText:created.id}).locator('.status')).toHaveText('Đã giao hàng');
  await page.getByRole('button',{name:'Đăng xuất',exact:true}).click();await expect(page.getByRole('button',{name:'Đăng nhập',exact:true})).toBeVisible();expect(await page.evaluate(()=>JSON.stringify(localStorage).includes('123456'))).toBe(false);
});

test('double submit and a lost request preserve the recipient and reuse the same key after lookup', async ({page}) => {
  await checkout(page);
  const keys: string[] = [];
  let release!: () => void;
  const gate = new Promise<void>(resolve => { release = resolve; });
  await page.route('**/api/orders', async route => {
    if (route.request().method() !== 'POST') return route.continue();
    keys.push(route.request().headers()['idempotency-key']);
    if (keys.length === 1) {
      await gate;
      return route.abort('connectionfailed');
    }
    return route.continue();
  });
  await page.locator('.checkout-form').evaluate((form: HTMLFormElement) => {
    form.requestSubmit();
    form.requestSubmit();
  });
  try {
    await expect(page.getByRole('dialog', {name:'Đang gửi đơn hàng'})).toBeVisible();
    await expect.poll(() => keys.length).toBe(1);
  } finally { release(); }
  const recovery = page.getByRole('dialog', {name:'Kiểm tra kết quả đặt hàng'});
  await expect(recovery).toBeVisible();
  await expect(recovery.getByText('Gửi lại cùng yêu cầu')).toHaveCount(0);
  const draft = await page.evaluate(() => JSON.parse(sessionStorage.getItem('vn-checkout-draft') || 'null'));
  expect(draft.customer.name).toBe('Người thử tương tác');
  await recovery.getByRole('button',{name:'Kiểm tra kết quả'}).click();
  await recovery.getByRole('button',{name:'Gửi lại cùng yêu cầu'}).click();
  await expect(page.getByRole('dialog',{name:'Đã nhận đơn hàng'})).toBeVisible();
  expect(keys).toHaveLength(2);
  expect(keys[1]).toBe(keys[0]);
  expect(await page.evaluate(() => sessionStorage.getItem('vn-checkout-draft'))).toBeNull();
});

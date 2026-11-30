import { test, expect, type Page } from '@playwright/test';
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

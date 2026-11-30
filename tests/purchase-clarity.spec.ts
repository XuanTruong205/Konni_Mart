import { test, expect, type Page } from '@playwright/test';
async function cart(page:Page,quantity=6){await page.addInitScript(n=>{localStorage.setItem('vn-cart',JSON.stringify([{productId:'tomato',quantity:n}]));localStorage.setItem('vn-cart-prices',JSON.stringify({tomato:28000}));},quantity);await page.goto('/#/cart');await expect(page.getByRole('button',{name:'Tiến hành đặt hàng'})).toBeEnabled();}

test('slow coupon response cannot restore a quote for an older cart',async({page})=>{
  await cart(page);let release!:()=>void;const gate=new Promise<void>(r=>release=r);let reached!:()=>void;const started=new Promise<void>(r=>reached=r);
  await page.route('**/api/checkout/quote',async route=>{const body=route.request().postDataJSON();if(body.coupon==='VUON10'){const response=await route.fetch();reached();await gate;await route.fulfill({response});}else await route.continue();});
  await page.getByRole('textbox',{name:'Mã ưu đãi'}).fill('VUON10');await page.getByRole('button',{name:'Áp dụng',exact:true}).click();await started;
  await page.getByRole('button',{name:'Bớt Cà chua Đà Lạt',exact:true}).click();release();
  await expect(page.getByRole('alert')).toContainText('Giỏ vừa thay đổi');await expect(page.locator('.coupon-applied')).toHaveCount(0);await expect(page.locator('.summary-total')).toContainText('165.000');
  await page.getByRole('button',{name:'Tiến hành đặt hàng'}).click();await expect(page.getByRole('dialog').locator('.summary-total')).toContainText('165.000');
});

test('quote failure can be retried without changing cart contents',async({page})=>{
  await page.route('**/api/checkout/quote',route=>route.fulfill({status:503,contentType:'application/json',body:JSON.stringify({error:'Tạm mất kết nối tính tiền.'})}),{times:1});
  await page.addInitScript(()=>localStorage.setItem('vn-cart',JSON.stringify([{productId:'tomato',quantity:1}])));await page.goto('/#/cart');await expect(page.getByRole('alert')).toContainText('Tạm mất kết nối');await expect(page.getByRole('button',{name:'Tiến hành đặt hàng'})).toBeDisabled();
  await page.getByRole('button',{name:'Kiểm tra lại sản phẩm'}).click();await expect(page.getByRole('button',{name:'Tiến hành đặt hàng'})).toBeEnabled();await expect(page.locator('.summary-total')).toContainText('53.000');await expect(page.locator('.quantity')).toContainText('1');
});

test('checkout makes total explicit, clears draft and normalizes a formatted phone',async({page})=>{
  await page.setViewportSize({width:390,height:844});await cart(page,1);await page.getByRole('button',{name:'Tiến hành đặt hàng'}).click();
  const dialog=page.getByRole('dialog');await expect(dialog.getByRole('button',{name:'Xác nhận đặt hàng'})).toContainText('53.000');
  await page.getByLabel('Họ và tên',{exact:true}).fill('Khách thử');await page.getByLabel('Số điện thoại',{exact:true}).fill('0912 345 678');await page.getByLabel('Địa chỉ nhận hàng',{exact:true}).fill('12 Nguyễn Huệ, Phường Sài Gòn');
  await page.getByText('Thông tin nhận hàng được lưu thế nào?',{exact:true}).click();await page.getByRole('button',{name:'Xóa thông tin nhận hàng',exact:true}).click();await expect(page.getByLabel('Họ và tên',{exact:true})).toHaveValue('');
  await page.getByLabel('Họ và tên',{exact:true}).fill('  Khách thử  ');await page.getByLabel('Số điện thoại',{exact:true}).fill('+84 912345678');await page.getByLabel('Địa chỉ nhận hàng',{exact:true}).fill('12 Nguyễn Huệ, Phường Sài Gòn');
  await page.getByRole('button',{name:'Xác nhận đặt hàng'}).click();await expect(page.getByRole('heading',{name:'Đã nhận đơn hàng',exact:true})).toBeVisible();await expect.poll(()=>page.evaluate(()=>sessionStorage.getItem('vn-checkout-draft'))).toBe(null);
});

test('expired drafts are cleared and checkout can return to cart without losing current input',async({page})=>{
  await page.addInitScript(()=>sessionStorage.setItem('vn-checkout-draft',JSON.stringify({savedAt:Date.now()-3*3600000,customer:{name:'Bản nháp cũ',phone:'0912345678',address:'Địa chỉ cũ đã lưu',note:''}})));
  await cart(page,1);await page.getByRole('button',{name:'Tiến hành đặt hàng'}).click();await expect(page.getByLabel('Họ và tên',{exact:true})).toHaveValue('');
  await page.getByLabel('Họ và tên',{exact:true}).fill('Bản nháp hiện tại');await page.getByRole('button',{name:'Quay lại giỏ hàng',exact:true}).click();await expect(page.getByRole('dialog')).toHaveCount(0);
  await page.getByRole('button',{name:'Tiến hành đặt hàng'}).click();await expect(page.getByLabel('Họ và tên',{exact:true})).toHaveValue('Bản nháp hiện tại');
});

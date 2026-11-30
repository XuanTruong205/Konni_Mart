import { test, expect } from '@playwright/test';
for(const width of [1440,390])test(`admin login is isolated from storefront and authenticates at ${width}px`,async({page})=>{
  await page.setViewportSize({width,height:900});await page.goto('/#/admin');
  await expect(page.getByRole('heading',{name:'Đăng nhập quản trị',exact:true})).toBeVisible();
  await expect(page.getByRole('combobox',{name:'Tìm sản phẩm'})).toHaveCount(0);await expect(page.locator('.desktop-nav,.bottom-nav,.announcement,.footer')).toHaveCount(0);
  await page.getByLabel('Email quản trị',{exact:true}).fill('admin@gmail.com');await page.getByLabel('Mật khẩu',{exact:true}).fill('wrong-password');await page.getByRole('button',{name:'Đăng nhập',exact:true}).click();await expect(page.getByRole('alert')).toHaveText('Email hoặc mật khẩu không đúng.');
  await page.getByLabel('Mật khẩu',{exact:true}).fill('123456');await page.getByRole('button',{name:'Hiện mật khẩu',exact:true}).click();await expect(page.getByLabel('Mật khẩu',{exact:true})).toHaveAttribute('type','text');await page.getByRole('button',{name:'Ẩn mật khẩu',exact:true}).click();
  await page.getByRole('button',{name:'Đăng nhập',exact:true}).click();await expect(page.getByRole('button',{name:'Đăng xuất',exact:true})).toBeVisible();await expect(page.getByRole('button',{name:'Nhật ký thao tác'})).toBeVisible();
  expect(await page.evaluate(()=>JSON.stringify({...localStorage,...sessionStorage}).includes('123456'))).toBe(false);
  await page.getByRole('button',{name:'Đăng xuất',exact:true}).click();await expect(page.getByRole('button',{name:'Đăng nhập',exact:true})).toBeVisible();await expect(page.getByLabel('Mật khẩu',{exact:true})).toHaveValue('');
  expect(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth)).toBe(true);
});

test('expired admin session 401 returns cleanly to login screen with message', async ({ page }) => {
  await page.setViewportSize({ width: 1440, height: 900 });
  await page.goto('/#/admin');
  await page.getByLabel('Email quản trị', { exact: true }).fill('admin@gmail.com');
  await page.getByLabel('Mật khẩu', { exact: true }).fill('123456');
  await page.getByRole('button', { name: 'Đăng nhập', exact: true }).click();
  await expect(page.getByRole('button', { name: 'Đăng xuất', exact: true })).toBeVisible();

  await page.route('**/api/admin/orders/query*', route =>
    route.fulfill({
      status: 401,
      contentType: 'application/json',
      body: JSON.stringify({ error: 'Phiên quản trị không hợp lệ hoặc đã hết hạn. Vui lòng đăng nhập lại.' }),
    }),
  );
  await page.locator('.ap-sidebar').getByRole('button', { name: 'Đơn hàng', exact: true }).click();
  await expect(page.getByRole('heading', { name: 'Đăng nhập quản trị', exact: true })).toBeVisible();
  await expect(page.getByRole('alert')).toContainText('Phiên quản trị không hợp lệ hoặc đã hết hạn');
});

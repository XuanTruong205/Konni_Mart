import {test,expect} from '@playwright/test';

test('a committed purchase survives a reload and reaches an already open Admin list',async({page,browser})=>{
  const admin=await browser.newContext();
  try{
    const staff=await admin.newPage();
    await staff.goto('http://127.0.0.1:5180/#/admin');
    await staff.locator('#admin-email').fill('admin@gmail.com');
    await staff.locator('#admin-password').fill('123456');
    await staff.locator('#admin-password').press('Enter');
    await expect(staff.getByRole('button',{name:'Đăng xuất'})).toBeVisible();
    await page.addInitScript(()=>{if(!sessionStorage.getItem('seed-cart')){
      localStorage.setItem('vn-cart',JSON.stringify([{productId:'tomato',quantity:1}]));
      sessionStorage.setItem('seed-cart','1');
    }});
    await page.goto('/#/cart');
    await page.getByRole('button',{name:'Tiến hành đặt hàng'}).click();
    await page.getByLabel('Họ và tên',{exact:true}).fill('Khách kiểm thử');
    await page.getByLabel('Số điện thoại',{exact:true}).fill('0912345678');
    await page.getByLabel('Địa chỉ nhận hàng',{exact:true}).fill('Địa chỉ cửa hàng kiểm thử');
    await page.getByRole('button',{name:'Xác nhận đặt hàng'}).click();
    const receipt=page.getByRole('dialog',{name:'Đã nhận đơn hàng'});
    await expect(receipt).toBeVisible();
    const id=await receipt.locator('p strong').innerText();
    await page.reload();
    await expect(receipt).toContainText(id);
    await expect(staff.locator('.order-card').filter({hasText:id})).toHaveCount(1,{timeout:15000});
    await receipt.getByRole('button',{name:'Xem đơn hàng'}).click();
    await page.reload();
    await expect(receipt).toHaveCount(0);
    await expect(page.locator('.order-card').filter({hasText:id})).toBeVisible();
  }finally{await admin.close();}
});

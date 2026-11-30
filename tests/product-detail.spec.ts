import { test, expect } from '@playwright/test';
for(const width of [1440,390]) {
  test(`product detail keeps a clear next action before and after adding at ${width}px`,async({page})=>{
    await page.setViewportSize({width,height:900});await page.goto('/#/catalog?product=carrot');
    const dialog=page.getByRole('dialog',{name:'Chi tiết sản phẩm'});await expect(dialog).toBeVisible();
    await dialog.getByRole('button',{name:/Thêm vào giỏ · 24.000/}).click();
    await expect(dialog.locator('.in-cart-status')).toContainText('Đã có 1 phần trong giỏ');
    await expect(dialog.getByRole('button',{name:/Xem giỏ hàng · 24.000/})).toBeVisible();
    await dialog.getByRole('button',{name:'Thêm Cà rốt hữu cơ',exact:true}).click();
    await expect(dialog.locator('.in-cart-status')).toContainText('Đã có 2 phần trong giỏ');
    await expect(dialog.getByRole('button',{name:/Xem giỏ hàng · 48.000/})).toBeVisible();
    await dialog.getByRole('button',{name:'Bớt Cà rốt hữu cơ',exact:true}).click();await dialog.getByRole('button',{name:'Bớt Cà rốt hữu cơ',exact:true}).click();
    await expect(dialog.getByRole('button',{name:/Thêm vào giỏ · 24.000/})).toBeVisible();
    await dialog.getByRole('button',{name:/Thêm vào giỏ · 24.000/}).click();
    await dialog.getByRole('button',{name:/Xem giỏ hàng · 24.000/}).click();
    await expect(page).toHaveURL(/#\/cart$/);await expect(page.getByRole('dialog')).toHaveCount(0);await expect(page.locator('.cart-line')).toContainText('Cà rốt hữu cơ');
  });
}

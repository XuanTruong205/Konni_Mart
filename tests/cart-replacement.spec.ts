import {test,expect} from '@playwright/test';

test('shopper explicitly replaces an unavailable cart line at the displayed unit price',async({page})=>{
  await page.route('**/api/catalog',async route=>{
    const response=await route.fetch();
    const catalog=await response.json();
    catalog.products.find((p:{id:string})=>p.id==='tomato').stock=0;
    await route.fulfill({response,json:catalog});
  });
  await page.addInitScript(()=>localStorage.setItem('vn-cart',JSON.stringify([{productId:'tomato',quantity:3}])));
  await page.goto('/#/cart');
  await page.getByText('Chọn món khác cùng danh mục').click();
  await expect(page.getByRole('button',{name:'Tiến hành đặt hàng'})).toBeDisabled();
  await page.getByRole('button',{name:/Đổi sang /}).first().click();
  await expect(page.getByRole('button',{name:'Tiến hành đặt hàng'})).toBeEnabled();
  const items=await page.evaluate(()=>JSON.parse(localStorage.getItem('vn-cart')!));
  expect(items).toHaveLength(1);
  expect(items[0].quantity).toBe(1);
  expect(items[0].productId).not.toBe('tomato');
});
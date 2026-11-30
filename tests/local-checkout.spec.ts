import {test,expect} from '@playwright/test';
test('device checkout persists locally without backend requests',async({page})=>{
  const calls:string[]=[];
  page.on('request',req=>{if(new URL(req.url()).pathname.startsWith('/api/'))calls.push(req.url());});
  await page.goto('/#/cart');
  await page.evaluate(()=>localStorage.setItem('vn-cart',JSON.stringify([{productId:'tomato',quantity:1}])));
  await page.reload();
  await page.getByRole('button',{name:'Tiến hành đặt hàng'}).click();
  await page.getByLabel('Họ và tên',{exact:true}).fill('Khách thử');
  await page.getByLabel('Số điện thoại',{exact:true}).fill('0912345678');
  await page.getByLabel('Địa chỉ nhận hàng',{exact:true}).fill('Địa chỉ thử trên thiết bị');
  await page.getByRole('button',{name:'Lưu đơn thử',exact:true}).click();
  await expect(page.getByRole('dialog',{name:'Đã lưu đơn trên thiết bị'})).toBeVisible();
  expect(await page.evaluate(()=>Object.keys(JSON.parse(localStorage.getItem('konni-device-orders')||'{}')).length)).toBe(1);
  expect(calls).toEqual([]);
});

import {test,expect} from '@playwright/test';
test('mobile area selection is searchable, remembered and passed to the order',async({page})=>{
 await page.setViewportSize({width:390,height:844});
 await page.route('**/api/catalog',async route=>{const response=await route.fetch();const data=await response.json();await route.fulfill({response,json:{...data,delivery:{areas:['Quận 1','Bình Thạnh'],supportPhone:''}}});});
 await page.goto('/');await page.locator('.storefront-mobile-area').click();await page.getByRole('textbox',{name:'Tìm khu vực',exact:true}).fill('binh thanh');await page.getByRole('button',{name:'Bình Thạnh',exact:true}).click();await expect(page.locator('.storefront-mobile-area')).toContainText('Bình Thạnh');
 await page.reload();await expect(page.locator('.storefront-mobile-area')).toContainText('Bình Thạnh');
 await page.getByRole('button',{name:'Thêm Cà chua Đà Lạt vào giỏ',exact:true}).click();await page.locator('.quick-cart').click();await page.getByRole('button',{name:'Tiến hành đặt hàng'}).click();await expect(page.getByLabel('Khu vực giao hàng',{exact:true})).toHaveValue('Bình Thạnh');
 await page.getByLabel('Họ và tên',{exact:true}).fill('Khách thử');await page.getByLabel('Số điện thoại',{exact:true}).fill('0912345678');await page.getByLabel('Địa chỉ nhận hàng',{exact:true}).fill('12 Đường thử, khu vực Bình Thạnh');
 const orderRequest=page.waitForRequest(r=>r.url().endsWith('/api/orders')&&r.method()==='POST');await page.getByRole('button',{name:'Xác nhận đặt hàng'}).click();expect((await orderRequest).postDataJSON().deliveryArea).toBe('Bình Thạnh');await expect(page.getByRole('heading',{name:'Đã nhận đơn hàng',exact:true})).toBeVisible();
});
test('revoked area is blocked on preflight without losing recipient or creating an order',async({page})=>{
 let revoked=false,posts=0;
 await page.route('**/api/catalog',async route=>{const response=await route.fetch();const data=await response.json();await route.fulfill({response,json:{...data,delivery:{areas:revoked?['Khu B']:['Khu A','Khu B'],supportPhone:''}}});});
 page.on('request',r=>{if(r.url().endsWith('/api/orders')&&r.method()==='POST')posts++;});
 await page.addInitScript(()=>{localStorage.setItem('vn-cart',JSON.stringify([{productId:'tomato',quantity:1}]));sessionStorage.setItem('vn-delivery-area',JSON.stringify('Khu A'));});
 await page.goto('/#/cart');await page.getByRole('button',{name:'Tiến hành đặt hàng'}).click();await page.getByLabel('Họ và tên',{exact:true}).fill('Khách giữ bản nháp');await page.getByLabel('Số điện thoại',{exact:true}).fill('0912345678');await page.getByLabel('Địa chỉ nhận hàng',{exact:true}).fill('12 Địa chỉ nhận ở Khu A');
 revoked=true;await page.getByRole('button',{name:'Xác nhận đặt hàng'}).click();await expect(page.getByText('Khu vực giao hàng chưa được chọn hoặc không còn được phục vụ. Vui lòng chọn lại.',{exact:true})).toBeVisible();expect(posts).toBe(0);await expect(page.getByLabel('Họ và tên',{exact:true})).toHaveValue('Khách giữ bản nháp');await page.getByLabel('Khu vực giao hàng',{exact:true}).selectOption('Khu B');
});
test('unconfigured coverage does not claim nationwide shipping or request location access',async({page})=>{
 await page.route('**/api/catalog',async route=>{const response=await route.fetch();const data=await response.json();await route.fulfill({response,json:{...data,delivery:{areas:[],supportPhone:''}}});});await page.goto('/');await page.locator('.delivery-address').click();await expect(page.getByRole('dialog')).toContainText('Cửa hàng chưa công bố danh sách khu vực');await expect(page.getByRole('dialog')).toContainText('chưa có báo giá riêng theo khu vực');
});

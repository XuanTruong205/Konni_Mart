import {test,expect,type APIRequestContext} from '@playwright/test';
test.setTimeout(70000); // Two cross-device polling cycles can legitimately take 30 seconds.
let token='';let original:Record<string,unknown>;
async function get(request:APIRequestContext,path:string){const r=await request.get(`/api/admin${path}`,{headers:{Authorization:`Bearer ${token}`}});expect(r.ok()).toBeTruthy();return r.json();}
async function put(request:APIRequestContext,path:string,data:unknown){const r=await request.put(`/api/admin${path}`,{headers:{Authorization:`Bearer ${token}`},data});expect(r.ok(),await r.text()).toBeTruthy();}
test.beforeEach(async({request})=>{token=(await(await request.post('/api/admin/login',{data:{email:'admin@gmail.com',password:'123456'}})).json()).token;original=await get(request,'/settings');});
test.afterEach(async({request})=>{await put(request,'/settings/cms',original.cms);await put(request,'/settings/store',original.store);});
test('Admin CMS edits reach an already open mobile storefront through API polling',async({page,request})=>{
  await page.setViewportSize({width:390,height:844});await page.goto('/');await expect(page.getByRole('heading',{name:/Mang cả khu vườn/})).toBeVisible();
  const current=original.cms as Record<string,unknown>;await put(request,'/settings/cms',{...current,heroTitle:'Rau mới từ cửa hàng của bạn',heroEyebrow:'ĐƯỢC QUẢN LÝ TỪ ADMIN',heroSubtitle:'Nội dung cập nhật qua API thật.',featuredProductIds:['tomato'],blocks:[{id:'hero',visible:true,order:2},{id:'featured',visible:true,order:1},{id:'categories',visible:false,order:3}]});
  // Different-device semantics: no BroadcastChannel/storage/focus signal is sent.
  await expect(page.getByRole('heading',{name:'Rau mới từ cửa hàng của bạn',exact:true})).toBeVisible({timeout:22000});await expect(page.locator('.categories-section')).toHaveCount(0);await expect(page.locator('.cms-featured .product-card')).toHaveCount(1);expect(await page.locator('.cms-featured').evaluate(el=>!!(el.compareDocumentPosition(document.querySelector('.cms-hero')!)&Node.DOCUMENT_POSITION_FOLLOWING))).toBe(true);
});
test('store fee announcement and CMS policy update without losing checkout recipient draft',async({page,request})=>{
  await page.addInitScript(()=>localStorage.setItem('vn-cart',JSON.stringify([{productId:'tomato',quantity:1}])));await page.goto('/#/cart');await page.getByRole('button',{name:'Tiến hành đặt hàng'}).click();await page.getByLabel('Họ và tên',{exact:true}).fill('Giữ người nhận đang nhập');
  await put(request,'/settings/store',{...(original.store as object),announcement:'Thông báo mới từ Admin',shippingFee:39000,freeShipThreshold:450000});
  await expect(page.locator('.announcement')).toContainText('Thông báo mới từ Admin',{timeout:22000});await expect(page.getByRole('dialog').locator('.summary-row').filter({hasText:'Giao hàng'})).toContainText('39.000',{timeout:22000});await expect(page.getByLabel('Họ và tên',{exact:true})).toHaveValue('Giữ người nhận đang nhập');
});
test('Admin can hide a category and update a live product through the same public API',async({page,request})=>{
  const response=await request.get('/api/catalog');const catalog=await response.json();const product=catalog.products.find((p:{id:string})=>p.id==='tomato');const category=(await get(request,'/categories')).find((c:{id:string})=>c.id===product.categoryId);
  await page.goto('/');await expect(page.getByRole('button',{name:'Thêm Cà chua Đà Lạt vào giỏ',exact:true}).first()).toBeVisible();
  try{await put(request,`/products/${product.id}`,{...product,name:'Cà chua cập nhật trực tiếp',price:29000});await expect(page.getByRole('button',{name:'Thêm Cà chua cập nhật trực tiếp vào giỏ',exact:true}).first()).toBeVisible({timeout:22000});await put(request,`/categories/${category.id}`,{...category,active:false});await expect(page.getByRole('button',{name:'Thêm Cà chua cập nhật trực tiếp vào giỏ',exact:true})).toHaveCount(0,{timeout:22000});}
  finally{await put(request,`/categories/${category.id}`,category);await put(request,`/products/${product.id}`,product);}
});

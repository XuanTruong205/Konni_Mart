import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import {networkInterfaces} from 'node:os';
import {Client} from 'pg';
import {chromium} from '@playwright/test';

const host=process.env.EXPO_PREVIEW_HOST || '127.0.0.1';
if(!Object.values(networkInterfaces()).flat().some(n=>n?.family==='IPv4' && n.address===host))
  throw Error('Chỉ chạy trên bản thử nội bộ.');
const pg=new Client({host:'127.0.0.1',port:55432,database:'postgres',user:'postgres',
  password:await readFile('data/pg-acceptance/postgres-password','utf8')});
const browser=await chromium.launch();
try {
  await pg.connect();
  await pg.query('SET default_transaction_read_only = on');
  const staff=await browser.newPage();
  await staff.goto('http://127.0.0.1:3015/#/admin',{waitUntil:'domcontentloaded'});
  await staff.locator('#admin-email').fill('admin@gmail.com');
  await staff.locator('#admin-password').fill(process.env.PILOT_ADMIN_PASSWORD);
  await staff.locator('#admin-password').press('Enter');
  await staff.getByRole('button',{name:'Đăng xuất'}).waitFor();

  const shop=await browser.newPage({viewport:{width:390,height:844}});
  await shop.goto('http://'+host+':5185',{waitUntil:'domcontentloaded'});
  await shop.getByRole('button',{name:'Thêm Cà chua Đà Lạt vào giỏ',exact:true}).first().click();
  await shop.locator('.bottom-nav').getByRole('button',{name:/Giỏ hàng/}).click();
  await shop.getByRole('button',{name:'Tiến hành đặt hàng'}).click();
  await shop.getByLabel('Họ và tên',{exact:true}).fill('Khách thử PostgreSQL');
  await shop.getByLabel('Số điện thoại',{exact:true}).fill('0912345678');
  await shop.getByLabel('Địa chỉ nhận hàng',{exact:true}).fill('Địa chỉ thử nghiệm nội bộ Konni Mart');
  const posted=shop.waitForResponse(r=>new URL(r.url()).pathname==='/api/orders'&&r.request().method()==='POST');
  await shop.getByRole('button',{name:'Xác nhận đặt hàng'}).click();
  const response=await posted;
  assert.equal(response.status(),201);
  const order=await response.json();
  const receipt=shop.getByRole('dialog',{name:'Đã nhận đơn hàng'});
  await receipt.getByText(order.id,{exact:true}).waitFor();
  await shop.reload({waitUntil:'domcontentloaded'});
  await receipt.getByText(order.id,{exact:true}).waitFor();

  const request=response.request();
  const headers=await request.allHeaders();
  const replay=await shop.request.post(request.url(),{headers:{
    Authorization:headers.authorization,'Idempotency-Key':headers['idempotency-key'],
  },data:request.postDataJSON()});
  assert.equal(replay.status(),200);
  assert.equal((await replay.json()).id,order.id);

  const result=await pg.query('SELECT id,data FROM public.orders WHERE request_key=$1',[headers['idempotency-key']]);
  assert.equal(result.rowCount,1);
  assert.equal(result.rows[0].id,order.id);
  const snapshot=typeof result.rows[0].data==='string'?JSON.parse(result.rows[0].data):result.rows[0].data;
  assert.equal(snapshot.total,order.total);
  assert.equal(snapshot.status,'pending');
  const journal=await pg.query("SELECT delta FROM public.stock_movements WHERE reference_id=$1 AND type='sale'",[order.id]);
  assert.deepEqual(journal.rows,[{delta:-1}]);

  const card=staff.locator('.order-card').filter({hasText:order.id});
  await card.waitFor({timeout:20000});
  assert.equal(await card.count(),1);
  assert.equal(await card.locator('.status').innerText(),'Chờ xác nhận');
  console.log(JSON.stringify({storefront:order.id,postgres:result.rows[0].id,admin:await card.locator('.order-card-header strong').innerText(),
    rows:result.rowCount,total:order.total,status:snapshot.status,retry:replay.status(),stockDelta:journal.rows[0].delta},null,2));
}finally{
  await browser.close();
  await pg.end();
}

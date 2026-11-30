import { test, before, after } from 'node:test';
import assert from 'node:assert/strict';
import { once } from 'node:events';
import { createApp } from './app.mjs';
import { openDatabase, listProducts } from './db.mjs';
import { setAdmin } from './admin-auth.mjs';

const db = await openDatabase(':memory:');
let adminKey='';
const server = createApp({ db, limits: false }).listen(0, '127.0.0.1');
let base, token, otherToken, createdId;
const customer = { name: 'Người mua thử', phone: '0912345678', address: '12 Đường Số 1, Phường Bến Thành, TP Hồ Chí Minh', note: '' };
async function call(path, { method = 'GET', body, auth = token, key } = {}) {
  const r = await fetch(`${base}/api${path}`, { method, headers: { ...(body ? { 'Content-Type': 'application/json' } : {}), ...(auth ? { Authorization: `Bearer ${auth}` } : {}), ...(key ? { 'Idempotency-Key': key } : {}) }, body: body ? JSON.stringify(body) : undefined });
  return { status: r.status, data: await r.json(), headers: r.headers };
}
before(async () => { if (!server.listening) await once(server, 'listening'); base = `http://127.0.0.1:${server.address().port}`; token = (await call('/sessions', { method: 'POST' })).data.token; otherToken = (await call('/sessions', { method: 'POST' })).data.token;await setAdmin(db,'admin@gmail.com','123456');adminKey=(await call('/admin/login',{method:'POST',body:{email:'admin@gmail.com',password:'123456'}})).data.token; });
after(async () => { await new Promise(resolve => server.close(resolve)); await db.close(); });

test('catalogue is public and API uses security headers', async () => {
  const r = await call('/catalog', { auth: '' }); assert.equal(r.status, 200); assert.equal(r.data.categories.length, 6); assert.equal(r.data.products.length, 14); assert.equal(r.headers.get('x-content-type-options'), 'nosniff'); assert.equal(r.headers.get('cache-control'), 'no-store');
});
test('orders require a valid guest session', async () => { assert.equal((await call('/orders', { auth: '' })).status, 401); });
test('server calculates coupon, shipping and total', async () => {
  const r = await call('/checkout/quote', { method: 'POST', body: { items: [{ productId: 'tomato', quantity: 6 }], coupon: 'VUON10' } });
  assert.equal(r.status, 200); assert.equal(r.data.subtotal, 168000); assert.equal(r.data.discount, 16800); assert.equal(r.data.shipping, 25000); assert.equal(r.data.total, 176200);
  const free = await call('/checkout/quote', { method: 'POST', body: { items: [{ productId: 'salmon', quantity: 3 }], coupon: 'VUON10' } });
  assert.equal(free.data.shipping, 0); assert.equal(free.data.discount, 50000);
});
test('invalid coupons, extra client price fields and duplicate quantities are rejected', async () => {
  assert.equal((await call('/checkout/quote', { method: 'POST', body: { items: [{ productId: 'tomato', quantity: 1 }], coupon: 'FAKE' } })).status, 400);
  assert.equal((await call('/checkout/quote', { method: 'POST', body: { items: [{ productId: 'tomato', quantity: 1 }], coupon: 'VUON10' } })).status, 400);
  assert.equal((await call('/checkout/quote', { method: 'POST', body: { items: [{ productId: 'tomato', quantity: 1, price: 1 }], coupon: '' } })).status, 400);
  assert.equal((await call('/checkout/quote', { method: 'POST', body: { items: [{ productId: 'tomato', quantity: 20 }, { productId: 'tomato', quantity: 20 }], coupon: '' } })).status, 409);
});
test('creating and retrying an order only deducts inventory once', async () => {
  const beforeStock = (await listProducts(db)).find(p => p.id === 'tomato').stock;
  const body = { items: [{ productId: 'tomato', quantity: 2 }], customer, coupon: '', paymentMethod: 'cod' };
  const first = await call('/orders', { method: 'POST', body, key: 'order-test-00000001' });
  const retry = await call('/orders', { method: 'POST', body, key: 'order-test-00000001' });
  assert.equal(first.status, 201); assert.equal(retry.status, 200); assert.equal(first.data.id, retry.data.id); assert.equal((await listProducts(db)).find(p => p.id === 'tomato').stock, beforeStock - 2); createdId = first.data.id;
});
test('a session cannot view another session order', async () => {
  assert.equal((await call(`/orders/${createdId}`, { auth: otherToken })).status, 404);
  assert.deepEqual((await call('/orders', { auth: otherToken })).data, []);
  assert.equal((await call(`/orders/${createdId}`)).status, 200);
});
test('order failures roll back and invalid customer data cannot create orders', async () => {
  const beforeStock = (await listProducts(db)).find(p => p.id === 'tomato').stock;
  const badStock = await call('/orders', { method: 'POST', key: 'order-test-00000002', body: { items: [{ productId: 'tomato', quantity: 99 }], customer, coupon: '', paymentMethod: 'cod' } });
  assert.equal(badStock.status, 409); assert.equal((await listProducts(db)).find(p => p.id === 'tomato').stock, beforeStock);
  assert.equal((await call('/orders', { method: 'POST', key: 'order-test-00000003', body: { items: [{ productId: 'tomato', quantity: 1 }], customer: { ...customer, phone: '123' }, coupon: '', paymentMethod: 'cod' } })).status, 400);
  assert.equal((await call('/orders', { method: 'POST', body: { items: [{ productId: 'tomato', quantity: 1 }], customer, coupon: '', paymentMethod: 'cod' } })).status, 400);
});
test('admin access is protected and cancellation restores stock exactly once', async () => {
  assert.equal((await call('/admin/orders')).status, 401);
  assert.equal((await call('/admin/orders', { auth: adminKey })).status, 200);
  const beforeStock = (await listProducts(db)).find(p => p.id === 'tomato').stock;
  const r = await call(`/admin/orders/${createdId}/status`, { method: 'PATCH', auth: adminKey, body: { status: 'cancelled' } });
  assert.equal(r.status, 200); assert.equal((await listProducts(db)).find(p => p.id === 'tomato').stock, beforeStock + 2);
  assert.equal((await call(`/admin/orders/${createdId}/status`, { method: 'PATCH', auth: adminKey, body: { status: 'cancelled' } })).status, 409);
  assert.equal((await listProducts(db)).find(p => p.id === 'tomato').stock, beforeStock + 2);
});
test('status transitions cannot skip fulfillment stages', async () => {
  const r = await call('/orders', { method: 'POST', key: 'order-test-00000004', body: { items: [{ productId: 'bread', quantity: 1 }], customer, coupon: '', paymentMethod: 'cod' } });
  assert.equal((await call(`/admin/orders/${r.data.id}/status`, { method: 'PATCH', auth: adminKey, body: { status: 'completed' } })).status, 409);
  for (const status of ['confirmed', 'shipping', 'completed']) assert.equal((await call(`/admin/orders/${r.data.id}/status`, { method: 'PATCH', auth: adminKey, body: { status } })).status, 200);
});
test('expired sessions are refused', async () => {
  await db.run('UPDATE sessions SET created_at = 0'); assert.equal((await call('/orders')).status, 401);
});

test('recovery is scoped to a session and a customer can cancel pending orders exactly once', async () => {
  token = (await call('/sessions', { method:'POST' })).data.token;
  otherToken = (await call('/sessions', { method:'POST' })).data.token;
  const stock=(await listProducts(db)).find(p=>p.id==='milk').stock;
  const key='recover-test-00000001';
  const order=(await call('/orders',{method:'POST',key,body:{items:[{productId:'milk',quantity:2}],customer,coupon:'',paymentMethod:'cod'}})).data;
  assert.equal((await call(`/order-requests/${key}`)).data.order.id,order.id);
  assert.equal((await call(`/order-requests/${key}`,{auth:otherToken})).data.order,null);
  assert.equal((await call(`/orders/${order.id}/cancel`,{method:'POST',auth:otherToken,body:{reason:''}})).status,404);
  const cancel=await call(`/orders/${order.id}/cancel`,{method:'POST',body:{reason:'Đổi kế hoạch'}});
  assert.equal(cancel.data.status,'cancelled');assert.equal(cancel.data.history.at(-1).reason,'Đổi kế hoạch');
  assert.equal((await call(`/orders/${order.id}/cancel`,{method:'POST',body:{reason:'Đổi kế hoạch'}})).status,200);
  assert.equal((await listProducts(db)).find(p=>p.id==='milk').stock,stock);
});

test('customer cancellation cannot race past store confirmation',async()=>{
  const order=(await call('/orders',{method:'POST',key:'cancel-race-00000001',body:{items:[{productId:'milk',quantity:1}],customer,coupon:'',paymentMethod:'cod'}})).data;
  await call(`/admin/orders/${order.id}/status`,{method:'PATCH',auth:adminKey,body:{status:'confirmed'}});
  assert.equal((await call(`/orders/${order.id}/cancel`,{method:'POST',body:{reason:''}})).status,409);
  assert.equal((await call(`/orders/${order.id}`)).data.status,'confirmed');
});

test('changed quote requires confirmation and retired products cannot be purchased',async()=>{
  const p=(await listProducts(db)).find(p=>p.id==='juice');
  const items=[{productId:p.id,quantity:1}];
  const old=(await call('/checkout/quote',{method:'POST',body:{items,coupon:''}})).data;
  const changed={...p,price:p.price+1000};
  assert.equal((await call(`/admin/products/${p.id}`,{method:'PUT',auth:adminKey,body:changed})).status,200);
  const rejected=await call('/orders',{method:'POST',key:'price-change-0000001',body:{items,customer,coupon:'',paymentMethod:'cod',expectedFingerprint:old.fingerprint}});
  assert.equal(rejected.status,409);assert.equal(rejected.data.code,'QUOTE_CHANGED');assert.equal(rejected.data.latestQuote.items[0].price,changed.price);
  assert.equal((await call('/order-requests/price-change-0000001')).data.order,null);
  const accepted=await call('/orders',{method:'POST',key:'price-change-0000001',body:{items,customer,coupon:'',paymentMethod:'cod',expectedFingerprint:rejected.data.latestQuote.fingerprint}});
  assert.equal(accepted.status,201);
  const after=(await listProducts(db)).find(product=>product.id===p.id);
  await call(`/admin/products/${p.id}`,{method:'PUT',auth:adminKey,body:{...after,price:p.price,active:false}});
  assert.equal((await call('/checkout/quote',{method:'POST',body:{items,coupon:''}})).status,409);
  assert.equal((await call(`/orders/${accepted.data.id}`)).data.items[0].price,changed.price);
  const logs=await call('/admin/audit',{auth:adminKey});assert.ok(logs.data.some(l=>l.action==='product.saved'));assert.ok(logs.data.some(l=>l.action==='order.status'));
  await call(`/admin/products/${p.id}`,{method:'PUT',auth:adminKey,body:{...after,price:p.price,active:true}});
});

test('configured delivery zones are checked by the server',async()=>{
  const restrictedDb=await openDatabase(':memory:');
  const restricted=createApp({db:restrictedDb,limits:false,deliveryAreas:['Khu A']}).listen(0,'127.0.0.1');await once(restricted,'listening');
  try{
    const url=`http://127.0.0.1:${restricted.address().port}/api`;
    const t=(await (await fetch(`${url}/sessions`,{method:'POST'})).json()).token;
    const r=await fetch(`${url}/orders`,{method:'POST',headers:{'Content-Type':'application/json',Authorization:`Bearer ${t}`,'Idempotency-Key':'restricted-zone-0001'},body:JSON.stringify({items:[{productId:'tomato',quantity:1}],customer,coupon:'',paymentMethod:'cod',deliveryArea:'Khu ngoài'})});
    assert.equal(r.status,400);assert.equal((await listProducts(restrictedDb)).find(p=>p.id==='tomato').stock,30);
  }finally{await new Promise(resolve=>restricted.close(resolve));await restrictedDb.close();}
});

test('admin settings, CMS updates and public product reviews reflect live in storefront APIs', async () => {
  const settingsRes = await call('/admin/settings', { auth: adminKey });
  assert.equal(settingsRes.status, 200);
  const { store, cms } = settingsRes.data;

  await call('/admin/settings/store', {
    method: 'PUT',
    auth: adminKey,
    body: { ...store, announcement: 'Khuyến mãi khai trương', shippingFee: 15000, freeShipThreshold: 200000 },
  });
  await call('/admin/settings/cms', {
    method: 'PUT',
    auth: adminKey,
    body: { ...cms, heroTitle: 'Rau sạch chuẩn Nhật mới về' },
  });

  const catRes = await call('/catalog', { auth: '' });
  assert.equal(catRes.status, 200);
  assert.equal(catRes.data.storefront.announcement, 'Khuyến mãi khai trương');
  assert.equal(catRes.data.storefront.heroTitle, 'Rau sạch chuẩn Nhật mới về');
  assert.equal(catRes.data.delivery.shippingFee, 15000);
  assert.equal(catRes.data.delivery.freeShipThreshold, 200000);

  const q = await call('/checkout/quote', { method: 'POST', body: { items: [{ productId: 'tomato', quantity: 2 }], coupon: '' } });
  assert.equal(q.data.shipping, 15000);

  const revPost = await call('/products/tomato/reviews', {
    method: 'POST',
    body: { customerName: 'Minh Thư', rating: 5, comment: 'Rất tươi ngon!' },
  });
  assert.equal(revPost.status, 201);
  await call(`/admin/reviews/${revPost.data.id}`, {
    method: 'PATCH',
    auth: adminKey,
    body: { reply: 'Cảm ơn chị Thư đã ủng hộ!' },
  });
  const pubRevs = await call('/products/tomato/reviews', { auth: '' });
  assert.equal(pubRevs.status, 200);
  assert.equal(pubRevs.data[0].reply, 'Cảm ơn chị Thư đã ủng hộ!');

  await call(`/admin/reviews/${revPost.data.id}`, {
    method: 'PATCH',
    auth: adminKey,
    body: { status: 'hidden' },
  });
  const hiddenRevs = await call('/products/tomato/reviews', { auth: '' });
  assert.equal(hiddenRevs.data.some(r => r.id === revPost.data.id), false);
});

test('FEFO batches, auto Zalo logs, loyalty earn/redeem, customer support/returns and COD risk flag work end-to-end', async () => {
  // 1. Add two batches with different expiry dates -> FEFO deducts earliest first
  const b1 = await call('/admin/batches', {
    method: 'POST',
    auth: adminKey,
    body: { productId: 'apple', batchCode: 'LOT-SOON', receivedAt: '2026-11-30', expiresAt: '2028-01-05', qty: 2, costPrice: 40000 },
  });
  const b2 = await call('/admin/batches', {
    method: 'POST',
    auth: adminKey,
    body: { productId: 'apple', batchCode: 'LOT-LATER', receivedAt: '2026-11-30', expiresAt: '2028-02-10', qty: 5, costPrice: 40000 },
  });
  assert.equal(b1.status, 201);
  assert.equal(b2.status, 201);

  // 2. Mark customer phone high risk in CRM
  const vipPhone = '0988776655';
  await call(`/admin/customers/${vipPhone}/note`, {
    method: 'PUT',
    auth: adminKey,
    body: { tags: ['Kiểm tra'], note: 'Hay đổi ý', riskOverride: 'high' },
  });

  // 3. Place order with deliverySlot -> deducts 2 from LOT-SOON and 1 from LOT-LATER, flags high_cod_risk
  const ordRes = await call('/orders', {
    method: 'POST',
    key: 'full-bridge-order-0001',
    body: {
      items: [{ productId: 'apple', quantity: 3 }],
      customer: { name: 'Lê Hoàng Long', phone: vipPhone, address: '88 Lê Lợi, Quận 1, TP Hồ Chí Minh', note: '' },
      coupon: '',
      deliverySlot: 'Sáng (08:00 - 11:00)',
      paymentMethod: 'cod',
    },
  });
  assert.equal(ordRes.status, 201);
  assert.equal(ordRes.data.deliverySlot, 'Sáng (08:00 - 11:00)');
  assert.equal(ordRes.data.riskFlag, 'high_cod_risk');

  const ov = await call('/admin/overview?days=30', { auth: adminKey });
  assert.ok(ov.data.actionQueue.some(q => q.id === 'high-risk-cod'));

  const batchesMid = await call('/admin/batches', { auth: adminKey });
  assert.equal(batchesMid.data.find(x => x.id === b1.data.id).remaining_qty, 0);
  assert.equal(batchesMid.data.find(x => x.id === b2.data.id).remaining_qty, 4);

  // 4. Transition confirmed -> shipping -> completed -> auto Zalo logs & auto loyalty points earned!
  for (const status of ['confirmed', 'shipping', 'completed']) {
    const stRes = await call(`/admin/orders/${ordRes.data.id}/status`, { method: 'PATCH', auth: adminKey, body: { status } });
    assert.equal(stRes.status, 200);
  }
  const detailAfter = await call(`/orders/${ordRes.data.id}`);
  assert.ok(detailAfter.data.pointsAwarded > 0);
  assert.equal(detailAfter.data.notifications.length, 3);

  const zLogs = await call('/admin/zalo/logs', { auth: adminKey });
  assert.ok(zLogs.data.some(l => l.order_id === ordRes.data.id && l.template_key === 'order.completed'));

  // 5. Customer checks loyalty and redeems points on next order, then cancels -> points & FEFO batch restored!
  const loy = await call(`/loyalty?phone=${vipPhone}`);
  assert.equal(loy.data.points, detailAfter.data.pointsAwarded);

  const qRedeem = await call('/checkout/quote', {
    method: 'POST',
    body: { items: [{ productId: 'apple', quantity: 1 }], coupon: '', customerPhone: vipPhone, redeemPoints: loy.data.points },
  });
  assert.equal(qRedeem.status, 200);
  assert.ok(qRedeem.data.pointsDiscount > 0);

  const ord2 = await call('/orders', {
    method: 'POST',
    key: 'full-bridge-order-0002',
    body: {
      items: [{ productId: 'apple', quantity: 1 }],
      customer: { name: 'Lê Hoàng Long', phone: vipPhone, address: '88 Lê Lợi, Quận 1, TP Hồ Chí Minh', note: '' },
      coupon: '',
      redeemPoints: loy.data.points,
      expectedFingerprint: qRedeem.data.fingerprint,
      paymentMethod: 'cod',
    },
  });
  assert.equal(ord2.status, 201);
  assert.equal((await call(`/loyalty?phone=${vipPhone}`)).data.points, 0);

  // Cancel ord2 -> points refunded AND LOT-LATER batch qty restored back to 4!
  await call(`/orders/${ord2.data.id}/cancel`, { method: 'POST', body: { reason: 'Đổi món' } });
  assert.equal((await call(`/loyalty?phone=${vipPhone}`)).data.points, loy.data.points);
  const batchesAfterCancel = await call('/admin/batches', { auth: adminKey });
  assert.equal(batchesAfterCancel.data.find(x => x.id === b2.data.id).remaining_qty, 4);

  // 6. Customer submits support ticket & return request on completed order -> Admin resolves -> customer sees resolution!
  const tkt = await call(`/orders/${ordRes.data.id}/tickets`, {
    method: 'POST',
    body: { category: 'quality', subject: 'Quả hơi chín', description: 'Nhờ shop kiểm tra giúp 1 quả táo.' },
  });
  assert.equal(tkt.status, 201);
  const ret = await call(`/orders/${ordRes.data.id}/returns`, {
    method: 'POST',
    body: { type: 'exchange', reason: 'Xin đổi 1 phần mới' },
  });
  assert.equal(ret.status, 201);

  await call(`/admin/tickets/${tkt.data.id}`, {
    method: 'PATCH',
    auth: adminKey,
    body: { status: 'resolved', resolution: 'Shop đã gửi bù 1 phần táo mới cho anh!' },
  });
  const supView = await call(`/orders/${ordRes.data.id}/support`);
  assert.equal(supView.data.tickets[0].resolution, 'Shop đã gửi bù 1 phần táo mới cho anh!');
  assert.equal(supView.data.returns[0].id, ret.data.id);
});

test('D02 idempotency conflicts on mismatched payload and D06 returns current status and actor on status races', async () => {
  const freshGuest = (await call('/sessions', { method: 'POST', auth: '' })).data.token;
  const key = 'wave0-idem-conflict-01';
  const baseBody = { items: [{ productId: 'bread', quantity: 1 }], customer, coupon: '', paymentMethod: 'cod' };
  const created = await call('/orders', { method: 'POST', auth: freshGuest, key, body: baseBody });
  assert.equal(created.status, 201);

  const sameReplay = await call('/orders', { method: 'POST', auth: freshGuest, key, body: baseBody });
  assert.equal(sameReplay.status, 200);
  assert.equal(sameReplay.data.id, created.data.id);

  const diffReplay = await call('/orders', {
    method: 'POST',
    auth: freshGuest,
    key,
    body: { ...baseBody, items: [{ productId: 'bread', quantity: 2 }] },
  });
  assert.equal(diffReplay.status, 409);
  assert.equal(diffReplay.data.code, 'IDEMPOTENCY_CONFLICT');

  const firstConfirm = await call(`/admin/orders/${created.data.id}/status`, {
    method: 'PATCH',
    auth: adminKey,
    body: { status: 'confirmed', reason: 'Đã nhận đơn' },
  });
  assert.equal(firstConfirm.status, 200);
  assert.equal(firstConfirm.data.updatedBy, 'admin@gmail.com');

  const secondConfirm = await call(`/admin/orders/${created.data.id}/status`, {
    method: 'PATCH',
    auth: adminKey,
    body: { status: 'confirmed' },
  });
  assert.equal(secondConfirm.status, 409);
  assert.equal(secondConfirm.data.code, 'ORDER_STATUS_CHANGED');
  assert.equal(secondConfirm.data.currentStatus, 'confirmed');
  assert.equal(secondConfirm.data.updatedBy, 'admin@gmail.com');
  assert.equal(secondConfirm.data.currentOrder.id, created.data.id);

  const guestCancelRace = await call(`/orders/${created.data.id}/cancel`, {
    method: 'POST',
    auth: freshGuest,
    body: { reason: 'Hủy trễ' },
  });
  assert.equal(guestCancelRace.status, 409);
  assert.equal(guestCancelRace.data.code, 'ORDER_STATUS_CHANGED');
  assert.equal(guestCancelRace.data.currentStatus, 'confirmed');
  assert.equal(guestCancelRace.data.updatedBy, 'store');
});

test('D04 concurrent orders racing for the last stock unit succeed once and roll back cleanly', async () => {
  const prod = (await listProducts(db)).find(p => p.id === 'salmon');
  const restoreStock = prod.stock;
  await call(`/admin/products/${prod.id}`, { method: 'PUT', auth: adminKey, body: { ...prod, stock: 1 } });

  const g1 = (await call('/sessions', { method: 'POST', auth: '' })).data.token;
  const g2 = (await call('/sessions', { method: 'POST', auth: '' })).data.token;
  const [r1, r2] = await Promise.all([
    call('/orders', {
      method: 'POST',
      auth: g1,
      key: 'wave0-last-unit-race-1',
      body: { items: [{ productId: 'salmon', quantity: 1 }], customer, coupon: '', paymentMethod: 'cod' },
    }),
    call('/orders', {
      method: 'POST',
      auth: g2,
      key: 'wave0-last-unit-race-2',
      body: { items: [{ productId: 'salmon', quantity: 1 }], customer, coupon: '', paymentMethod: 'cod' },
    }),
  ]);
  const statuses = [r1.status, r2.status].sort((a, b) => a - b);
  assert.deepEqual(statuses, [201, 409]);
  assert.equal((await listProducts(db)).find(p => p.id === 'salmon').stock, 0);

  const loserAuth = r1.status === 409 ? g1 : g2;
  const loserKey = r1.status === 409 ? 'wave0-last-unit-race-1' : 'wave0-last-unit-race-2';
  assert.equal((await call(`/order-requests/${loserKey}`, { auth: loserAuth })).data.order, null);

  await call(`/admin/products/${prod.id}`, { method: 'PUT', auth: adminKey, body: { ...prod, stock: restoreStock } });
});

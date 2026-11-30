import { test, before, after } from 'node:test';
import assert from 'node:assert/strict';
import { once } from 'node:events';
import { createApp } from './app.mjs';
import { openDatabase, listProducts } from './db.mjs';
import { setAdmin } from './admin-auth.mjs';

const db = await openDatabase(':memory:');
const server = createApp({ db, limits: false }).listen(0, '127.0.0.1');
let base, ownerToken, warehouseToken, ordersToken, guestToken, orderId;

async function call(path, { method = 'GET', body, auth = ownerToken, key } = {}) {
  const r = await fetch(`${base}/api${path}`, {
    method,
    headers: {
      ...(body ? { 'Content-Type': 'application/json' } : {}),
      ...(auth ? { Authorization: `Bearer ${auth}` } : {}),
      ...(key ? { 'Idempotency-Key': key } : {}),
    },
    body: body ? JSON.stringify(body) : undefined,
  });
  const text = await r.text();
  let data = null;
  try { data = JSON.parse(text); } catch { data = text; }
  return { status: r.status, data, headers: r.headers };
}

before(async () => {
  await once(server, 'listening');
  base = `http://127.0.0.1:${server.address().port}`;
  await setAdmin(db, 'owner@konni.vn', 'owner123', { role: 'owner', name: 'Chủ Shop' });
  await setAdmin(db, 'kho@konni.vn', 'kho12345', { role: 'staff_warehouse', name: 'NV Kho' });
  await setAdmin(db, 'don@konni.vn', 'don12345', { role: 'staff_orders', name: 'NV Đơn' });

  ownerToken = (await call('/admin/login', { method: 'POST', auth: '', body: { email: 'owner@konni.vn', password: 'owner123' } })).data.token;
  warehouseToken = (await call('/admin/login', { method: 'POST', auth: '', body: { email: 'kho@konni.vn', password: 'kho12345' } })).data.token;
  ordersToken = (await call('/admin/login', { method: 'POST', auth: '', body: { email: 'don@konni.vn', password: 'don12345' } })).data.token;
  guestToken = (await call('/sessions', { method: 'POST', auth: '' })).data.token;

  const created = await call('/orders', {
    method: 'POST',
    auth: guestToken,
    key: 'admin-portal-e2e-0001',
    body: {
      items: [{ productId: 'tomato', quantity: 6 }],
      customer: { name: 'Nguyễn Minh Anh', phone: '0912345678', address: '12 Nguyễn Huệ, Quận 1, TP HCM', note: 'Giao sáng' },
      coupon: 'VUON10',
      paymentMethod: 'cod',
    },
  });
  orderId = created.data.id;
});

after(async () => {
  await new Promise(resolve => server.close(resolve));
  await db.close();
});

test('RBAC blocks unauthorized endpoints and masks PII for warehouse staff', async () => {
  assert.equal((await call('/admin/users', { auth: ordersToken })).status, 403);
  assert.equal((await call('/admin/cod', { auth: warehouseToken })).status, 403);
  assert.equal((await call('/admin/backup', { auth: ordersToken })).status, 403);

  const whOrders = await call('/admin/orders/query?page=1&limit=10', { auth: warehouseToken });
  assert.equal(whOrders.status, 200);
  const found = whOrders.data.items.find(o => o.id === orderId);
  assert.ok(found);
  assert.match(found.customer.phone, /\*\*\*/);
  assert.match(found.customer.address, /\*\*\*/);

  const ordOrders = await call('/admin/orders/query?page=1&limit=10', { auth: ordersToken });
  assert.equal(ordOrders.data.items.find(o => o.id === orderId).customer.phone, '0912345678');
});

test('maker-checker approval is required for large warehouse adjustments and executes on owner approval', async () => {
  const before = (await listProducts(db)).find(p => p.id === 'carrot').stock;
  const reqRes = await call('/admin/inventory/adjust', {
    method: 'POST',
    auth: warehouseToken,
    body: { productId: 'carrot', type: 'import', delta: 40, reason: 'Nhập lô lớn từ Đà Lạt' },
  });
  assert.equal(reqRes.status, 202);
  assert.equal(reqRes.data.approvalRequired, true);
  assert.equal((await listProducts(db)).find(p => p.id === 'carrot').stock, before);

  // Warehouse staff cannot approve
  assert.equal((await call(`/admin/approvals/${reqRes.data.approvalId}/review`, {
    method: 'POST',
    auth: warehouseToken,
    body: { decision: 'approved', note: 'Tự duyệt' },
  })).status, 403);

  // Owner approves -> stock increases and movement is recorded
  const aprRes = await call(`/admin/approvals/${reqRes.data.approvalId}/review`, {
    method: 'POST',
    auth: ownerToken,
    body: { decision: 'approved', note: 'Đã kiểm tra phiếu nhập' },
  });
  assert.equal(aprRes.status, 200);
  assert.equal((await listProducts(db)).find(p => p.id === 'carrot').stock, before + 40);

  const movements = await call('/admin/inventory/movements?productId=carrot');
  assert.ok(movements.data.some(m => m.reference_id === reqRes.data.approvalId && m.delta === 40));
});

test('fulfillment, order completion, COD reconciliation and double-reconcile prevention', async () => {
  assert.equal((await call(`/admin/orders/${orderId}/fulfillment`, {
    method: 'PATCH',
    auth: ordersToken,
    body: { fulfillmentStage: 'picking', shipperName: 'Anh Tư', deliverySlot: 'Sáng (08:00 - 11:00)' },
  })).status, 200);

  for (const status of ['confirmed', 'shipping', 'completed']) {
    assert.equal((await call(`/admin/orders/${orderId}/status`, {
      method: 'PATCH',
      auth: ordersToken,
      body: { status },
    })).status, 200);
  }

  const codBefore = await call('/admin/cod', { auth: ownerToken });
  const target = codBefore.data.unreconciledOrders.find(o => o.id === orderId);
  assert.ok(target);

  const rec = await call('/admin/cod/reconcile', {
    method: 'POST',
    auth: ownerToken,
    body: { orderIds: [orderId], shipperName: 'Anh Tư', actualAmount: target.total, note: 'Đã thu đủ tiền mặt' },
  });
  assert.equal(rec.status, 201);
  assert.equal(rec.data.variance, 0);

  // Cannot reconcile same order twice
  assert.equal((await call('/admin/cod/reconcile', {
    method: 'POST',
    auth: ownerToken,
    body: { orderIds: [orderId], shipperName: 'Anh Tư', actualAmount: target.total, note: 'Trùng' },
  })).status, 409);
});

test('suppliers, purchase order receiving, batches, markdown, stocktake and category protection', async () => {
  assert.equal((await call('/admin/categories/vegetables', { method: 'DELETE' })).status, 409);

  assert.equal((await call('/admin/suppliers/farm-dl', {
    method: 'PUT',
    body: { id: 'farm-dl', name: 'Nông trại Xanh Đà Lạt', contactName: 'Chú Bảy', phone: '0909111222', paymentTerms: 'Công nợ 7 ngày', active: true },
  })).status, 200);

  const po = await call('/admin/purchase-orders', {
    method: 'POST',
    body: { supplierId: 'farm-dl', items: [{ productId: 'broccoli', orderedQty: 15, unitCost: 22000 }], note: 'Nhập bổ sung' },
  });
  assert.equal(po.status, 201);

  const stockBefore = (await listProducts(db)).find(p => p.id === 'broccoli').stock;
  const recv = await call(`/admin/purchase-orders/${po.data.id}/receive`, {
    method: 'POST',
    body: { receivedItems: [{ productId: 'broccoli', qty: 15, expiresAt: '2026-12-03' }] },
  });
  assert.equal(recv.status, 200);
  assert.equal(recv.data.status, 'received');
  assert.equal((await listProducts(db)).find(p => p.id === 'broccoli').stock, stockBefore + 15);

  const batches = await call('/admin/batches');
  const lot = batches.data.find(b => b.product_id === 'broccoli');
  assert.ok(lot);
  const md = await call(`/admin/batches/${lot.id}/markdown`, { method: 'POST', body: { discountPercent: 25 } });
  assert.equal(md.status, 200);

  const st = await call('/admin/stocktakes', {
    method: 'POST',
    body: { title: 'Kiểm kê nhanh', items: [{ productId: 'apple', countedQty: 25 }] },
  });
  assert.equal(st.status, 201);
  assert.equal((await call(`/admin/stocktakes/${st.data.id}/finalize`, { method: 'POST' })).status, 200);
  assert.equal((await listProducts(db)).find(p => p.id === 'apple').stock, 25);
});

test('promotions simulator, CRM, overview financials, reports and CSV export', async () => {
  assert.equal((await call('/admin/promotions/FREESHIP50', {
    method: 'PUT',
    body: { code: 'FREESHIP50', title: 'Miễn phí ship đơn từ 50k', type: 'freeship', minimum: 50000, active: true },
  })).status, 200);

  const sim = await call('/admin/promotions/simulate', {
    method: 'POST',
    body: { items: [{ productId: 'tomato', quantity: 3 }], coupon: 'FREESHIP50' },
  });
  assert.equal(sim.status, 200);
  assert.equal(sim.data.shipping, 0);

  const ov = await call('/admin/overview?days=30');
  assert.equal(ov.status, 200);
  assert.ok(ov.data.financials.completedRevenue > 0);
  assert.ok(ov.data.financials.reconciledCodTotal > 0);

  const crm = await call('/admin/customers');
  assert.equal(crm.status, 200);
  assert.ok(crm.data.some(c => c.rawPhoneHash === '0912345678'));

  const rep = await call('/admin/reports');
  assert.equal(rep.status, 200);
  assert.ok(rep.data.profitLoss.netRevenue > 0);

  const csvRes = await fetch(`${base}/api/admin/export/orders`, { headers: { Authorization: `Bearer ${ownerToken}` } });
  assert.equal(csvRes.status, 200);
  assert.match(csvRes.headers.get('content-type') || '', /text\/csv/);
  const csvBytes = new Uint8Array(await csvRes.arrayBuffer());
  assert.deepEqual([...csvBytes.slice(0, 3)], [0xef, 0xbb, 0xbf]);
  const csvText = new TextDecoder().decode(csvBytes);
  assert.match(csvText, /Mã đơn/);

  // Returns create + bulk approve with restock
  const retStockBefore = (await listProducts(db)).find(p => p.id === 'tomato').stock;
  const ret = await call('/admin/returns', {
    method: 'POST',
    auth: ordersToken,
    body: { orderId, type: 'exchange', items: [{ productId: 'tomato', name: 'Cà chua Đà Lạt', quantity: 1 }], refundAmount: 0, restock: true, reason: 'Đổi bó rau tươi hơn' },
  });
  assert.equal(ret.status, 201);
  assert.equal(ret.data.status, 'pending');
  const bulk = await call('/admin/returns/bulk-review', {
    method: 'POST',
    auth: ownerToken,
    body: { returnIds: [ret.data.id], decision: 'approved' },
  });
  assert.equal(bulk.status, 200);
  assert.deepEqual(bulk.data.updated, [ret.data.id]);
  assert.equal((await listProducts(db)).find(p => p.id === 'tomato').stock, retStockBefore + 1);
});

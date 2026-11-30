import { test } from 'node:test';
import assert from 'node:assert/strict';
import { once } from 'node:events';
import { randomUUID } from 'node:crypto';
import { mkdtemp, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { createApp } from './app.mjs';
import { openDatabase, listProducts } from './db.mjs';
import { setAdmin } from './admin-auth.mjs';

const customer = { name: 'Khách tích hợp', phone: '0912345678', address: '12 Nguyễn Huệ, Quận 1, TP Hồ Chí Minh', note: '' };
const iso = value => new Date(value).toISOString();
const day = value => new Date(value).toLocaleDateString('en-CA', { timeZone: 'Asia/Ho_Chi_Minh' });

async function fixture(t, { enabled = true, path = ':memory:' } = {}) {
  const db = await openDatabase(path);
  let now = Date.now();
  await setAdmin(db, 'admin@gmail.com', '123456');
  const server = createApp({ db, limits: false, deliveryEnabled: enabled, deliveryNow: () => now }).listen(0, '127.0.0.1');
  await once(server, 'listening');
  t.after(async () => {
    await new Promise(resolve => server.close(resolve));
    await db.close();
  });
  const base = `http://127.0.0.1:${server.address().port}`;
  let guest = '';
  let admin = '';
  async function call(p, { method = 'GET', body, auth = guest, key } = {}) {
    const response = await fetch(`${base}/api${p}`, {
      method,
      headers: {
        ...(auth ? { Authorization: `Bearer ${auth}` } : {}),
        ...(body ? { 'Content-Type': 'application/json' } : {}),
        ...(key ? { 'Idempotency-Key': key } : {}),
      },
      body: body ? JSON.stringify(body) : undefined,
    });
    return { status: response.status, data: await response.json(), headers: response.headers };
  }
  guest = (await call('/sessions', { method: 'POST', auth: '' })).data.token;
  admin = (await call('/admin/login', { method: 'POST', auth: '', body: { email: 'admin@gmail.com', password: '123456' } })).data.token;
  const config = {
    enabled: true,
    areas: [{
      id: 'q1',
      name: 'Quận 1',
      active: true,
      fee: 27000,
      freeAbove: 300000,
      addresses: [{ id: 'addr-1', label: customer.address, aliases: ['12 Nguyễn Huệ, TP Hồ Chí Minh'], active: true }],
      slots: [{ id: 'slot-1', startsAt: iso(now + 2 * 3600000), endsAt: iso(now + 3 * 3600000), cutoffAt: iso(now + 3600000), capacity: 1, surcharge: 3000, active: true }],
    }],
  };
  async function save(settings = config) {
    const previous = await call('/admin/delivery/settings', { auth: admin });
    return call('/admin/delivery/settings', { method: 'PUT', auth: admin, body: { expectedRevision: previous.data.revision, settings } });
  }
  async function draft(auth = guest, address = customer.address) {
    const verified = await call('/delivery/verify-address', { method: 'POST', auth, body: { areaId: 'q1', address } });
    assert.equal(verified.status, 200);
    assert.equal(verified.data.status, 'verified');
    const delivery = { areaId: 'q1', slotId: 'slot-1', verificationId: verified.data.verificationId, expiresAt: verified.data.expiresAt };
    const q = await call('/checkout/quote', { method: 'POST', auth, body: { items: [{ productId: 'tomato', quantity: 1 }], coupon: '', delivery } });
    assert.equal(q.status, 200, JSON.stringify(q.data));
    return { items: [{ productId: 'tomato', quantity: 1 }], coupon: '', customer: { ...customer, address }, paymentMethod: 'cod', expectedFingerprint: q.data.fingerprint, delivery };
  }
  return { db, server, base, call, guest, admin, config, save, draft, get now() { return now; }, advance(ms) { now += ms; } };
}

test('delivery requires both rollout switches and explicit Admin authentication', async t => {
  const f = await fixture(t, { enabled: false });
  for (const auth of ['', f.guest]) {
    for (const method of ['GET', 'PUT']) {
      assert.equal((await f.call('/admin/delivery/settings', { auth, method, body: method === 'PUT' ? {} : undefined })).status, 401);
    }
  }
  assert.equal((await f.call('/delivery/areas', { auth: '' })).status, 401);
  assert.equal((await f.call('/catalog')).data.delivery.contractVersion, undefined);
  assert.equal((await f.save()).status, 200);
  assert.equal((await f.call('/catalog')).data.delivery.contractVersion, undefined);
  assert.equal((await f.call('/delivery/areas')).data.code, 'DELIVERY_UNAVAILABLE');
  const input = { items: [{ productId: 'tomato', quantity: 1 }], coupon: '', delivery: { areaId: 'q1', slotId: 'slot-1', verificationId: 'unknown', expiresAt: iso(f.now + 60000) } };
  assert.equal((await f.call('/checkout/quote', { method: 'POST', body: input })).data.code, 'DELIVERY_UNAVAILABLE');
});

test('configured v1 exposes safe choices, regional fees, surcharge and server expiry', async t => {
  const f = await fixture(t);
  assert.equal((await f.call('/catalog')).data.delivery.contractVersion, undefined);
  assert.equal((await f.save()).status, 200);
  assert.equal((await f.call('/catalog')).data.delivery.contractVersion, 1);
  const areas = await f.call('/delivery/areas');
  assert.deepEqual(areas.data.areas, [{ id: 'q1', name: 'Quận 1', active: true }]);
  assert.equal(areas.headers.get('cache-control'), 'no-store');
  const slots = await f.call(`/delivery/slots?areaId=q1&date=${day(f.now + 2 * 3600000)}`);
  assert.equal(slots.data.slots[0].available, true);
  assert.equal(slots.data.slots[0].capacity, undefined);
  assert.equal(slots.data.slots[0].count, undefined);
  const input = await f.draft();
  input.delivery.expiresAt = iso(f.now + 999999999);
  const q = await f.call('/checkout/quote', { method: 'POST', body: { items: input.items, coupon: '', delivery: input.delivery } });
  assert.equal(q.data.shipping, 30000);
  assert.equal(q.data.total, 58000);
  assert.equal(Date.parse(q.data.expiresAt), f.now + 5 * 60000);
  assert.equal(Date.parse(q.data.delivery.expiresAt), f.now + 15 * 60000);
  const free = await f.call('/checkout/quote', { method: 'POST', body: { items: [{ productId: 'salmon', quantity: 2 }], coupon: '', delivery: input.delivery } });
  assert.equal(free.data.shipping, 3000);
});

test('address list handles ambiguity, unsupported input and candidate tampering', async t => {
  const f = await fixture(t);
  f.config.areas[0].addresses.push({ id: 'addr-2', label: '12 Nguyễn Huệ, Tòa B, Quận 1, TP Hồ Chí Minh', aliases: ['12 Nguyễn Huệ, TP Hồ Chí Minh'], active: true });
  await f.save();
  const body = { areaId: 'q1', address: '12 Nguyễn Huệ, TP Hồ Chí Minh' };
  assert.equal((await f.call('/delivery/verify-address', { method: 'POST', body })).data.candidates.length, 2);
  const selected = await f.call('/delivery/verify-address', { method: 'POST', body: { ...body, candidateId: 'addr-2' } });
  assert.equal(selected.data.address, f.config.areas[0].addresses[1].label);
  assert.equal((await f.call('/delivery/verify-address', { method: 'POST', body: { ...body, candidateId: 'fake' } })).data.code, 'ADDRESS_AMBIGUOUS');
  assert.equal((await f.call('/delivery/verify-address', { method: 'POST', body: { areaId: 'q1', address: '99 Địa chỉ không nằm trong danh sách' } })).data.status, 'unsupported');
});

test('Admin freeship promotions apply to the regional delivery quote', async t => {
  const f = await fixture(t);
  await f.save();
  const input = await f.draft();
  const promo = await f.call('/admin/promotions/FREEDEMO', {
    method: 'PUT',
    auth: f.admin,
    body: { code: 'FREEDEMO', title: 'Mã miễn phí giao hàng thử', type: 'freeship', percent: 0, minimum: 0, maximum: 0, active: true },
  });
  assert.equal(promo.status, 200);
  const q = await f.call('/checkout/quote', { method: 'POST', body: { items: input.items, coupon: 'FREEDEMO', delivery: input.delivery } });
  assert.equal(q.status, 200);
  assert.equal(q.data.shipping, 0);
});

test('verification binds the session, original address, active region and disabling slot rejects order while keeping customer draft', async t => {
  const f = await fixture(t);
  await f.save();
  const input = await f.draft();
  const other = (await f.call('/sessions', { method: 'POST', auth: '' })).data.token;
  const send = (body = input, auth = f.guest) => f.call('/orders', { method: 'POST', body, auth, key: randomUUID() });
  assert.equal((await send(input, other)).data.code, 'ADDRESS_VERIFICATION_EXPIRED');
  assert.equal((await send({ ...input, delivery: { ...input.delivery, areaId: 'different-area' } })).data.code, 'AREA_UNAVAILABLE');
  assert.equal((await send({ ...input, customer: { ...customer, address: '99 Địa chỉ khác hoàn toàn, TP Hồ Chí Minh' } })).data.code, 'ADDRESS_CHANGED');
  assert.equal((await send({ ...input, delivery: { ...input.delivery, shipping: 0 } })).status, 400);

  // Wave 1 check: Admin disables the selected slot right after quote -> saved (another slot active) and order rejected with SLOT_UNAVAILABLE
  const disabledSlot = structuredClone(f.config);
  disabledSlot.areas[0].slots[0].active = false;
  disabledSlot.areas[0].slots.push({
    id: 'slot-2',
    startsAt: iso(f.now + 4 * 3600000),
    endsAt: iso(f.now + 5 * 3600000),
    cutoffAt: iso(f.now + 3 * 3600000),
    capacity: 2,
    surcharge: 0,
    active: true,
  });
  assert.equal((await f.save(disabledSlot)).status, 200);
  assert.equal((await send()).data.code, 'SLOT_UNAVAILABLE');

  const removed = structuredClone(f.config);
  removed.areas[0].addresses[0].active = false;
  removed.enabled = false;
  await f.save(removed);
  assert.equal((await send()).data.code, 'DELIVERY_UNAVAILABLE');

  await f.save();
  f.advance(16 * 60000);
  input.delivery.expiresAt = iso(f.now + 86400000);
  assert.equal((await send()).data.code, 'ADDRESS_VERIFICATION_EXPIRED');
  assert.equal((await f.db.get('SELECT COUNT(*) AS n FROM orders')).n, 0);
  assert.equal((await listProducts(f.db)).find(p => p.id === 'tomato').stock, 30);
});

test('orders require issued current quotes, reject changed fees and preserve snapshots', async t => {
  const f = await fixture(t);
  await f.save();
  const input = await f.draft();
  const changed = structuredClone(f.config);
  changed.areas[0].fee = 42000;
  await f.save(changed);
  const reject = await f.call('/orders', { method: 'POST', body: input, key: randomUUID() });
  assert.equal(reject.data.code, 'QUOTE_CHANGED');
  assert.equal(reject.data.latestQuote.shipping, 45000);
  input.expectedFingerprint = reject.data.latestQuote.fingerprint;
  assert.equal((await f.call('/orders', { method: 'POST', body: input, key: randomUUID() })).data.code, 'QUOTE_CHANGED');
  const q = await f.call('/checkout/quote', { method: 'POST', body: { items: input.items, coupon: '', delivery: input.delivery } });
  input.expectedFingerprint = q.data.fingerprint;
  const order = await f.call('/orders', { method: 'POST', body: input, key: randomUUID() });
  assert.equal(order.status, 201);
  assert.equal(order.data.shipping, 45000);
  assert.equal(order.data.delivery.address, customer.address);
  assert.equal(order.data.delivery.verificationMethod, 'store-address-list');
  assert.equal(order.data.delivery.startsAt, f.config.areas[0].slots[0].startsAt);
  changed.areas[0].name = 'Tên vùng mới';
  changed.areas[0].fee = 99000;
  await f.save(changed);
  assert.equal((await f.call(`/orders/${order.data.id}`)).data.delivery.areaName, 'Quận 1');
  assert.equal((await f.call(`/orders/${order.data.id}`)).data.shipping, 45000);
});

test('two requests for the last slot produce one reservation; retry survives expiry and disabled service', async t => {
  const f = await fixture(t);
  await f.save();
  const input1 = await f.draft();
  const other = (await f.call('/sessions', { method: 'POST', auth: '' })).data.token;
  const input2 = await f.draft(other);
  const key1 = randomUUID();
  const key2 = randomUUID();
  const results = await Promise.all([
    f.call('/orders', { method: 'POST', body: input1, key: key1 }),
    f.call('/orders', { method: 'POST', body: input2, auth: other, key: key2 }),
  ]);
  assert.deepEqual(results.map(r => r.status).sort(), [201, 409]);
  assert.equal(results.find(r => r.status === 409).data.code, 'SLOT_UNAVAILABLE');
  assert.equal((await f.db.get('SELECT COUNT(*) AS n FROM delivery_reservations WHERE released = 0')).n, 1);
  assert.equal((await listProducts(f.db)).find(p => p.id === 'tomato').stock, 29);
  const firstWon = results[0].status === 201;
  f.advance(4 * 3600000);
  await f.save({ enabled: false, areas: [] });
  const retry = await f.call('/orders', { method: 'POST', body: firstWon ? input1 : input2, auth: firstWon ? f.guest : other, key: firstWon ? key1 : key2 });
  assert.equal(retry.status, 200);
  assert.equal(retry.data.id, results.find(r => r.status === 201).data.id);
  assert.equal((await f.call(`/order-requests/${firstWon ? key1 : key2}`, { auth: firstWon ? f.guest : other })).data.order.id, retry.data.id);
});

test('customer and Admin cancellations release stock and delivery capacity once', async t => {
  const f = await fixture(t);
  await f.save();
  const input = await f.draft();
  const order = (await f.call('/orders', { method: 'POST', body: input, key: randomUUID() })).data;
  const cancel = () => f.call(`/orders/${order.id}/cancel`, { method: 'POST', body: { reason: 'Đổi kế hoạch' } });
  assert.equal((await cancel()).status, 200);
  assert.equal((await cancel()).status, 200);
  assert.equal((await f.db.get('SELECT released FROM delivery_reservations WHERE order_id = ?', order.id)).released, 1);
  assert.equal((await listProducts(f.db)).find(p => p.id === 'tomato').stock, 30);
  const next = (await f.call('/orders', { method: 'POST', body: await f.draft(), key: randomUUID() })).data;
  await f.call(`/admin/orders/${next.id}/status`, { method: 'PATCH', auth: f.admin, body: { status: 'confirmed' } });
  assert.equal((await f.call(`/orders/${next.id}/cancel`, { method: 'POST', body: { reason: '' } })).status, 409);
  assert.equal((await f.db.get('SELECT released FROM delivery_reservations WHERE order_id = ?', next.id)).released, 0);
  assert.equal((await f.call(`/admin/orders/${next.id}/status`, { method: 'PATCH', auth: f.admin, body: { status: 'cancelled' } })).status, 200);
  assert.equal((await listProducts(f.db)).find(p => p.id === 'tomato').stock, 30);
});

test('a reservation write failure rolls back the order, inventory and reservation together', async t => {
  const f = await fixture(t);
  await f.save();
  const input = await f.draft();
  t.mock.method(console, 'error', () => {});
  await f.db.exec("CREATE TRIGGER fail_delivery_write BEFORE INSERT ON delivery_reservations BEGIN SELECT RAISE(ABORT,'simulated write failure'); END");
  const key = randomUUID();
  assert.equal((await f.call('/orders', { method: 'POST', body: input, key })).status, 500);
  assert.equal((await listProducts(f.db)).find(p => p.id === 'tomato').stock, 30);
  assert.equal((await f.db.get('SELECT COUNT(*) AS n FROM orders')).n, 0);
  assert.equal((await f.db.get('SELECT COUNT(*) AS n FROM delivery_reservations')).n, 0);
  await f.db.exec('DROP TRIGGER fail_delivery_write');
  assert.equal((await f.call('/orders', { method: 'POST', body: input, key })).status, 201);
});

test('expired quotes, closed slots and Vietnam calendar dates are enforced', async t => {
  const f = await fixture(t);
  await f.save();
  const input = await f.draft();
  f.advance(6 * 60000);
  assert.equal((await f.call('/orders', { method: 'POST', body: input, key: randomUUID() })).data.code, 'QUOTE_CHANGED');
  f.advance(55 * 60000);
  const fresh = await f.call('/delivery/verify-address', { method: 'POST', body: { areaId: 'q1', address: customer.address } });
  input.delivery = { ...input.delivery, verificationId: fresh.data.verificationId, expiresAt: fresh.data.expiresAt };
  assert.equal((await f.call('/checkout/quote', { method: 'POST', body: { items: input.items, coupon: '', delivery: input.delivery } })).data.code, 'SLOT_CUTOFF');
  assert.equal((await f.call('/delivery/slots?areaId=q1&date=2000-01-01')).status, 400);
  assert.equal((await f.call('/delivery/slots?areaId=q1&date=2099-01-01')).status, 400);
  const config = structuredClone(f.config);
  config.areas[0].slots[0].startsAt = iso(Date.parse(`${day(f.now)}T18:00:00Z`) + 86400000);
  config.areas[0].slots[0].endsAt = iso(Date.parse(config.areas[0].slots[0].startsAt) + 3600000);
  config.areas[0].slots[0].cutoffAt = iso(Date.parse(config.areas[0].slots[0].startsAt) - 3600000);
  await f.save(config);
  const actualDate = day(config.areas[0].slots[0].startsAt);
  assert.equal((await f.call(`/delivery/slots?areaId=q1&date=${actualDate}`)).data.slots.length, 1);
});

test('Admin optimistic revisions, duplicate IDs and booked schedule changes are rejected', async t => {
  const f = await fixture(t);
  const old = (await f.call('/admin/delivery/settings', { auth: f.admin })).data;
  await f.save();
  assert.equal((await f.call('/admin/delivery/settings', { method: 'PUT', auth: f.admin, body: { expectedRevision: old.revision, settings: f.config } })).data.code, 'DELIVERY_SETTINGS_CHANGED');
  const duplicate = structuredClone(f.config);
  duplicate.areas.push(duplicate.areas[0]);
  assert.equal((await f.save(duplicate)).status, 400);
  const input = await f.draft();
  await f.call('/orders', { method: 'POST', body: input, key: randomUUID() });
  const moved = structuredClone(f.config);
  moved.areas[0].slots[0].endsAt = iso(f.now + 4 * 3600000);
  assert.equal((await f.save(moved)).data.code, 'SLOT_ALREADY_BOOKED');
  const logs = (await f.call('/admin/audit', { auth: f.admin })).data;
  const settingsLogs = logs.filter(l => l.action === 'delivery.settings');
  assert.equal(settingsLogs.length, 1);
  assert.ok(!JSON.stringify(settingsLogs).includes(customer.address));
});

test('settings, verification, issued quotes and reservations persist across DB connections and restart', async t => {
  const directory = await mkdtemp(join(tmpdir(), 'konni-delivery-'));
  const path = join(directory, 'delivery.sqlite');
  const f = await fixture(t, { path });
  await f.save();
  const input = await f.draft();
  const db2 = await openDatabase(path);
  const server2 = createApp({ db: db2, limits: false, deliveryEnabled: true }).listen(0, '127.0.0.1');
  await once(server2, 'listening');
  const base2 = `http://127.0.0.1:${server2.address().port}/api`;
  t.after(async () => {
    await new Promise(resolve => server2.close(resolve));
    await db2.close();
    await rm(directory, { recursive: true, force: true });
  });
  assert.equal((await (await fetch(`${base2}/catalog`)).json()).delivery.contractVersion, 1);
  const response = await fetch(`${base2}/orders`, {
    method: 'POST',
    headers: { Authorization: `Bearer ${f.guest}`, 'Content-Type': 'application/json', 'Idempotency-Key': randomUUID() },
    body: JSON.stringify(input),
  });
  assert.equal(response.status, 201);
  assert.equal((await f.call(`/delivery/slots?areaId=q1&date=${day(f.now + 2 * 3600000)}`)).data.slots[0].available, false);
});

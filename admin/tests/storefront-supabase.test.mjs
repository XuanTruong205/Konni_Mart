import { describe, it, before, after } from 'node:test';
import assert from 'node:assert/strict';
import { once } from 'node:events';
import { randomUUID, scryptSync } from 'node:crypto';
import { createPool } from '../server/db.mjs';
import { createApp } from '../server/app.mjs';

const isolatedDatabase = process.env.KONNI_CHECKOUT_TEST_DATABASE_URL;

describe('Storefront /api/v1 trên PostgreSQL cách ly', { skip: !isolatedDatabase }, () => {
  let pool;
  let server;
  let baseUrl;
  let createdOrderId = null;
  let orderCancelled = false;
  let tempStaffId = null;
  let testSlotTemplate = null;

  before(async () => {
    pool = createPool(isolatedDatabase);
    process.env.KONNI_SCHEDULED_DELIVERY = '1';
    const app = createApp(pool);
    server = app.listen(0, '127.0.0.1');
    if (!server.listening) await once(server, 'listening');
    baseUrl = `http://127.0.0.1:${server.address().port}`;
  });

  after(async () => {
    if (server) await new Promise((resolve) => server.close(resolve));
    if (pool) {
      if (createdOrderId) {
        if (!orderCancelled) {
          await pool.query(
            `UPDATE public.branch_products
             SET reserved_qty = GREATEST(0, reserved_qty - 3)
             WHERE branch_id = 'konni-main' AND product_id = 'sku-ca-rot-500g'`
          );
        }
        await pool.query('DELETE FROM public.stock_movements WHERE reference_id = $1', [createdOrderId]);
        await pool.query('DELETE FROM public.outbox_events WHERE aggregate_id = $1', [createdOrderId]);
        await pool.query('DELETE FROM public.orders WHERE id = $1', [createdOrderId]);
      }
      if (testSlotTemplate) {
        await pool.query('DELETE FROM public.delivery_slot_capacities WHERE slot_template_id=$1', [testSlotTemplate]);
        await pool.query('DELETE FROM public.delivery_slot_templates WHERE id=$1', [testSlotTemplate]);
      }
      if (tempStaffId) {
        await pool.query('DELETE FROM public.audit_logs WHERE actor_staff_id = $1', [tempStaffId]);
        await pool.query('DELETE FROM public.staff_users WHERE id = $1', [tempStaffId]);
      }
      await pool.end();
    }
  });

  it('Acceptance Case #2 + Admin Sync: giữ khung giờ một lần, tra đúng mã, Admin tiếp nhận và hủy hoàn tồn', async () => {
    // 1. Bootstrap buyer session
    const bootRes = await fetch(`${baseUrl}/api/v1/sessions/bootstrap`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ channel: 'zalo_mini_app' }),
    });
    assert.equal(bootRes.status, 201);
    const { sessionToken } = await bootRes.json();
    assert.ok(sessionToken);

    const authHeaders = {
      'Content-Type': 'application/json',
      Authorization: `Bearer ${sessionToken}`,
      'X-Contract-Version': '1',
    };

    // 2. Read initial stock of 'sku-ca-rot-500g' on Supabase
    const beforeStock = await pool.query(
      "SELECT on_hand_qty, reserved_qty, online_available_qty FROM public.branch_products WHERE branch_id = 'konni-main' AND product_id = 'sku-ca-rot-500g'"
    );
    const initialReserved = beforeStock.rows[0].reserved_qty;

    const areasRes = await fetch(baseUrl + '/api/v1/delivery/areas?branchId=konni-main');
    assert.equal(areasRes.status, 200);
    const area = (await areasRes.json()).areas.find((row) => row.name === 'Phường Tân Phong, Quận 7');
    assert.ok(area);
    const address = '105 Nguyễn Đức Cảnh, Phường Tân Phong, Quận 7';
    const verify = (value) => fetch(baseUrl + '/api/v1/delivery/verify-address', {
      method: 'POST', headers: authHeaders, body: JSON.stringify({ areaId: area.id, address: value }),
    });
    assert.equal((await (await verify('123 Đường ngoài vùng giao')).json()).status, 'out_of_zone');
    const verification = await (await verify(address)).json();
    assert.equal(verification.status, 'verified');
    const tomorrow = new Date(Date.now() + 86400000)
      .toLocaleDateString('en-CA', { timeZone: 'Asia/Ho_Chi_Minh' });
    testSlotTemplate = 'checkout-test-' + randomUUID();
    await pool.query(
      `INSERT INTO public.delivery_slot_templates (id, branch_id, label, start_time, end_time, default_capacity)
       VALUES ($1,'konni-main','Khung giờ nghiệm thu','08:00','10:00',1)`,
      [testSlotTemplate]
    );
    const slotsRes = await fetch(baseUrl + '/api/v1/delivery/slots?' +
      new URLSearchParams({ areaId: area.id, date: tomorrow }));
    assert.equal(slotsRes.status, 200);
    const slot = (await slotsRes.json()).slots.find((row) => row.available && row.id.endsWith(':' + testSlotTemplate));
    assert.ok(slot);
    const delivery = { areaId: area.id, verificationId: verification.verificationId, slotId: slot.id };

    // 3. Request quote from PostgreSQL
    const quoteRes = await fetch(`${baseUrl}/api/v1/checkout/quote`, {
      method: 'POST',
      headers: authHeaders,
      body: JSON.stringify({
        items: [{ productId: 'sku-ca-rot-500g', qty: 3, isMustHave: true }],
        delivery,
        deliveryArea: 'Phường Tân Phong, Quận 7',
      }),
    });
    assert.equal(quoteRes.status, 200);
    const quote = await quoteRes.json();
    assert.equal(quote.subtotal, 54000);
    assert.ok(new Date(quote.expiresAt) > new Date());
    assert.ok(quote.fingerprint);

    // 4. Submit order TWICE with the same Idempotency-Key (Acceptance Case #2)
    const idemKey = `test-idem-${Date.now()}`;
    const orderPayload = {
      items: [{ productId: 'sku-ca-rot-500g', qty: 3, isMustHave: true }],
      recipient: {
        name: 'Khách Kiểm Thử Supabase',
        phone: '0912345678',
        address: '105 Nguyễn Đức Cảnh, Phường Tân Phong, Quận 7',
        note: 'Test đồng bộ trực tiếp Supabase',
      },
      deliveryArea: 'Phường Tân Phong, Quận 7',
      expectedFingerprint: quote.fingerprint,
      delivery,
    };

    const submit = (body = orderPayload) => fetch(baseUrl + '/api/v1/orders', {
      method: 'POST',
      headers: { ...authHeaders, 'Idempotency-Key': idemKey },
      body: JSON.stringify(body),
    });
    const replies = await Promise.all([submit(), submit()]);
    const created = replies.find((reply) => reply.status === 201);
    assert.ok(created);
    const firstOrder = await created.json();
    createdOrderId = firstOrder.id;
    const replay = replies.find((reply) => reply.status === 200);
    assert.ok(replay);
    assert.equal((await replay.json()).id, firstOrder.id);
    const changed = await submit({ ...orderPayload, recipient: {
      ...orderPayload.recipient, note: 'Thông tin khác',
    } });
    assert.equal(changed.status, 409);
    assert.equal((await changed.json()).error.code, 'IDEMPOTENCY_CONFLICT');

    const midStock = await pool.query(
      "SELECT reserved_qty FROM public.branch_products WHERE branch_id = 'konni-main' AND product_id = 'sku-ca-rot-500g'"
    );
    assert.equal(midStock.rows[0].reserved_qty, initialReserved + 3);

    const booked = await pool.query('SELECT c.id, c.booked_count FROM public.orders o JOIN public.delivery_slot_capacities c ON c.id=o.slot_capacity_id WHERE o.id=$1', [firstOrder.id]);
    assert.equal(booked.rows[0].booked_count, 1);
    assert.equal(firstOrder.delivery.slotId, slot.id);
    const full = await fetch(baseUrl + '/api/v1/orders', {
      method: 'POST', headers: { ...authHeaders, 'Idempotency-Key': idemKey + '-another' }, body: JSON.stringify(orderPayload),
    });
    assert.equal(full.status, 409);
    assert.equal((await full.json()).error.code, 'DELIVERY_SLOT_UNAVAILABLE');

    // 5. Network drop recovery via /api/v1/order-requests/:key
    const recRes = await fetch(`${baseUrl}/api/v1/order-requests/${idemKey}`, { headers: authHeaders });
    assert.equal(recRes.status, 200);
    const rec = await recRes.json();
    assert.equal(rec.status, 'completed');
    assert.equal(rec.order.id, firstOrder.id);
    const saved = await pool.query('SELECT id FROM public.orders WHERE id = $1', [rec.order.id]);
    assert.deepEqual(saved.rows, [{ id: firstOrder.id }]);

    const otherSession = await fetch(baseUrl + '/api/v1/sessions/bootstrap', {
      method: 'POST', headers: { 'Content-Type': 'application/json' }, body: '{}',
    });
    const { sessionToken: otherToken } = await otherSession.json();
    const lookup = (headers) => fetch(baseUrl + '/api/v1/orders/lookup-verify', {
      method: 'POST', headers,
      body: JSON.stringify({ orderId: firstOrder.id, recipientPhone: orderPayload.recipient.phone }),
    });
    assert.equal((await lookup(authHeaders)).status, 200);
    const otherLookup = await lookup({ ...authHeaders, Authorization: 'Bearer ' + otherToken });
    assert.equal(otherLookup.status, 404);
    assert.equal((await otherLookup.json()).error.code, 'ORDER_NOT_FOUND');

    // 6. Verify order appears in Admin /api/v1/admin/orders via ephemeral staff user
    tempStaffId = randomUUID();
    const staffEmail = `${tempStaffId}@example.invalid`;
    const staffPassword = randomUUID();
    const salt = randomUUID();
    const hash = ['scrypt', salt, scryptSync(staffPassword, salt, 64).toString('hex')].join('$');
    await pool.query(
      'INSERT INTO public.staff_users (id, email, full_name, password_hash) VALUES ($1, $2, $3, $4)',
      [tempStaffId, staffEmail, 'E2E Verifier', hash]
    );
    await pool.query(
      'INSERT INTO public.staff_branch_roles (staff_id, branch_id, role) VALUES ($1, $2, $3)',
      [tempStaffId, 'konni-main', 'branch_manager']
    );

    const loginRes = await fetch(`${baseUrl}/api/v1/admin/auth/login`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email: staffEmail, password: staffPassword }),
    });
    assert.equal(loginRes.status, 200);
    const { token: staffToken } = await loginRes.json();

    const adminListRes = await fetch(`${baseUrl}/api/v1/admin/orders?branch_id=konni-main`, {
      headers: { Authorization: `Bearer ${staffToken}` },
    });
    assert.equal(adminListRes.status, 200);
    const adminList = await adminListRes.json();
    assert.ok(adminList.items.some((o) => o.id === firstOrder.id), 'Order must appear immediately in Admin list');


    const adminOrder = adminList.items.find((row) => row.id === firstOrder.id);
    const claim = () => fetch(baseUrl + '/api/v1/admin/orders/' + firstOrder.id + '/claim', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', Authorization: 'Bearer ' + staffToken },
      body: JSON.stringify({ branch_id: 'konni-main', expectedVersion: adminOrder.version }),
    });
    const claimRes = await claim();
    assert.equal(claimRes.status, 200);
    assert.equal((await claimRes.json()).order_status, 'confirmed');
    const staleClaim = await claim();
    assert.equal(staleClaim.status, 409);
    assert.equal((await staleClaim.json()).error.code, 'VERSION_CONFLICT');
    const buyerDetail = await fetch(baseUrl + '/api/v1/orders/' + firstOrder.id, { headers: authHeaders });
    assert.equal((await buyerDetail.json()).statuses.order, 'confirmed');

    // 7. Cancel before picking -> releases reserved stock back to initialReserved
    const cancelRes = await fetch(`${baseUrl}/api/v1/orders/${firstOrder.id}/cancel`, {
      method: 'POST',
      headers: { ...authHeaders, 'Idempotency-Key': `${idemKey}-cancel` },
      body: JSON.stringify({ reason: 'Hoàn tất kiểm thử tự động' }),
    });
    assert.equal(cancelRes.status, 200);
    const cancelled = await cancelRes.json();
    assert.equal(cancelled.statuses.order, 'cancelled');
    orderCancelled = true;
    const repeatedCancel = await fetch(baseUrl + '/api/v1/orders/' + firstOrder.id + '/cancel', {
      method: 'POST',
      headers: { ...authHeaders, 'Idempotency-Key': idemKey + '-cancel' },
      body: JSON.stringify({ reason: 'Hoàn tất kiểm thử tự động' }),
    });
    assert.equal(repeatedCancel.status, 200);

    const afterStock = await pool.query(
      "SELECT reserved_qty FROM public.branch_products WHERE branch_id = 'konni-main' AND product_id = 'sku-ca-rot-500g'"
    );
    assert.equal(afterStock.rows[0].reserved_qty, initialReserved);
    const released = await pool.query('SELECT booked_count FROM public.delivery_slot_capacities WHERE id=$1', [booked.rows[0].id]);
    assert.equal(released.rows[0].booked_count, 0);
  });
  it('kiểm địa chỉ khớp vùng cả khi giao hàng chưa bật khung giờ', async () => {
    process.env.KONNI_SCHEDULED_DELIVERY = '0';
    try {
      const start = await fetch(baseUrl + '/api/v1/sessions/bootstrap', {
        method: 'POST', headers: { 'Content-Type': 'application/json' }, body: '{}',
      });
      const { sessionToken } = await start.json();
      const headers = {
        Authorization: 'Bearer ' + sessionToken,
        'Content-Type': 'application/json',
        'X-Contract-Version': '1',
      };
      const quote = (input) => fetch(baseUrl + '/api/v1/checkout/quote', {
        method: 'POST', headers, body: JSON.stringify(input),
      });
      const input = {
        branchId: 'konni-main', items: [{ productId: 'sku-ca-rot-500g', qty: 3 }],
        fulfillmentMethod: 'delivery', deliveryArea: 'Phường Tân Phong, Quận 7',
      };
      const invalid = await quote({ ...input, deliveryAddress: '25 Đường thử, Hà Đông, Hà Nội' });
      assert.equal(invalid.status, 409);
      assert.equal((await invalid.json()).error.code, 'ADDRESS_OUT_OF_ZONE');
      const valid = await quote({ ...input, deliveryAddress: '25 Nguyen Duc Canh, Tan Phong, Q.7' });
      assert.equal(valid.status, 200);
      assert.equal((await valid.json()).shipping, 15000);
      const pickup = await quote({ ...input, fulfillmentMethod: 'counter_pickup' });
      assert.equal(pickup.status, 200);
      assert.equal((await pickup.json()).shipping, 0);
    } finally {
      process.env.KONNI_SCHEDULED_DELIVERY = '1';
    }
  });

  it('chỉ chủ đơn đã giao được xác nhận nhận hàng và giữ riêng trạng thái COD', async () => {
    process.env.KONNI_SCHEDULED_DELIVERY = '0';
    let id;
    const productId = 'sku-ca-rot-500g';
    try {
      const bootstrap = () => fetch(baseUrl + '/api/v1/sessions/bootstrap', {
        method: 'POST', headers: { 'Content-Type': 'application/json' }, body: '{}',
      }).then(response => response.json());
      const { sessionToken } = await bootstrap();
      const headers = {
        Authorization: 'Bearer ' + sessionToken, 'Content-Type': 'application/json',
        'X-Contract-Version': '1', 'Idempotency-Key': randomUUID(),
      };
      const post = (path, body, authHeaders = headers) => fetch(baseUrl + path, {
        method: 'POST', headers: authHeaders, body: JSON.stringify(body),
      });
      const input = {
        branchId: 'konni-main', items: [{ productId, qty: 1 }], fulfillmentMethod: 'counter_pickup',
      };
      const quote = await post('/api/v1/checkout/quote', input);
      assert.equal(quote.status, 200);
      const created = await post('/api/v1/orders', {
        ...input, expectedFingerprint: (await quote.json()).fingerprint,
        recipient: { name: 'Khách nghiệm thu', phone: '0912345678' },
      });
      assert.equal(created.status, 201);
      id = (await created.json()).id;
      const confirmPath = '/api/v1/orders/' + id + '/confirm-receipt';
      assert.equal((await post(confirmPath, {})).status, 409);
      await pool.query("UPDATE public.orders SET order_status='confirmed', fulfillment_status='delivered' WHERE id=$1", [id]);
      const { sessionToken: secondToken } = await bootstrap();
      const unauthorized = await post(confirmPath, {}, { ...headers, Authorization: 'Bearer ' + secondToken });
      assert.equal(unauthorized.status, 404);
      const results = await Promise.all([post(confirmPath, {}), post(confirmPath, {})]);
      for (const response of results) {
        assert.equal(response.status, 200);
        const order = await response.json();
        assert.equal(order.statuses.order, 'completed');
        assert.equal(order.statuses.payment, 'unpaid');
        assert.equal(order.statuses.codReconciliation, 'pending_collection');
        assert.equal(order.history.filter((entry) => entry.status === 'completed').length, 1);
      }
    } finally {
      if (id) {
        await pool.query("UPDATE public.branch_products SET reserved_qty=reserved_qty-1 WHERE branch_id='konni-main' AND product_id=$1", [productId]);
        await pool.query('DELETE FROM public.stock_movements WHERE reference_id=$1', [id]);
        await pool.query('DELETE FROM public.outbox_events WHERE aggregate_id=$1', [id]);
        await pool.query('DELETE FROM public.orders WHERE id=$1', [id]);
      }
      process.env.KONNI_SCHEDULED_DELIVERY = '1';
    }
  });

});

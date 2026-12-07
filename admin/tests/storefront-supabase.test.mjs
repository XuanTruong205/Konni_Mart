import { isolatedTestDatabase } from './database-target.mjs';
import { describe, it, before, after } from 'node:test';
import assert from 'node:assert/strict';
import { once } from 'node:events';
import { randomUUID, scryptSync } from 'node:crypto';
import { createPool } from '../server/db.mjs';
import { createApp } from '../server/app.mjs';

const isolatedDatabase = isolatedTestDatabase();

describe('Storefront /api/v1 trên PostgreSQL cách ly', { skip: !isolatedDatabase }, () => {
  let pool;
  let server;
  let baseUrl;
  let createdOrderId = null;
  let orderCancelled = false;
  let tempStaffId = null;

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
             WHERE branch_id = 'konni-main' AND product_id = 'carrot'`
          );
        }
        await pool.query('DELETE FROM public.stock_movements WHERE reference_id = $1', [createdOrderId]);
        await pool.query('DELETE FROM public.outbox_events WHERE aggregate_id = $1', [createdOrderId]);
        await pool.query('DELETE FROM public.orders WHERE id = $1', [createdOrderId]);
      }
      if (tempStaffId) {
        await pool.query('DELETE FROM public.audit_logs WHERE actor_staff_id = $1', [tempStaffId]);
        await pool.query('DELETE FROM public.staff_users WHERE id = $1', [tempStaffId]);
      }
      await pool.end();
    }
  });

  it('Acceptance Case #2 + Admin Sync: places idempotent KM order on Supabase, recovers by key, appears in Admin, and cancels releasing stock once', async () => {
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

    // 2. Read initial stock of 'carrot' on Supabase
    const beforeStock = await pool.query(
      "SELECT on_hand_qty, reserved_qty, online_available_qty FROM public.branch_products WHERE branch_id = 'konni-main' AND product_id = 'carrot'"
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
    const slotsRes = await fetch(baseUrl + '/api/v1/delivery/slots?' +
      new URLSearchParams({ areaId: area.id, date: tomorrow }));
    assert.equal(slotsRes.status, 200);
    const slot = (await slotsRes.json()).slots.find((row) => row.available);
    assert.ok(slot);
    const slotTemplate = slot.id.split(':')[1];
    const capacityRes = await pool.query(
      'SELECT id FROM public.delivery_slot_capacities WHERE branch_id=$1 AND service_date=$2 AND slot_template_id=$3',
      ['konni-main', tomorrow, slotTemplate]
    );
    if (capacityRes.rowCount) {
      await pool.query('UPDATE public.delivery_slot_capacities SET capacity=1 WHERE id=$1 AND booked_count=0', [capacityRes.rows[0].id]);
    } else {
      await pool.query(
        'INSERT INTO public.delivery_slot_capacities (branch_id, service_date, slot_template_id, capacity) VALUES ($1,$2,$3,1)',
        ['konni-main', tomorrow, slotTemplate]
      );
    }
    const delivery = { areaId: area.id, verificationId: verification.verificationId, slotId: slot.id };

    // 3. Request quote from PostgreSQL
    const quoteRes = await fetch(`${baseUrl}/api/v1/checkout/quote`, {
      method: 'POST',
      headers: authHeaders,
      body: JSON.stringify({
        items: [{ productId: 'carrot', qty: 3, isMustHave: true }],
        delivery,
        deliveryArea: 'Phường Tân Phong, Quận 7',
      }),
    });
    assert.equal(quoteRes.status, 200);
    const quote = await quoteRes.json();
    assert.equal(quote.subtotal, 72000);
    assert.ok(new Date(quote.expiresAt) > new Date());
    assert.ok(quote.fingerprint);

    // 4. Submit order TWICE with the same Idempotency-Key (Acceptance Case #2)
    const idemKey = `test-idem-${Date.now()}`;
    const orderPayload = {
      items: [{ productId: 'carrot', qty: 3, isMustHave: true }],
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
      "SELECT reserved_qty FROM public.branch_products WHERE branch_id = 'konni-main' AND product_id = 'carrot'"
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
      "SELECT reserved_qty FROM public.branch_products WHERE branch_id = 'konni-main' AND product_id = 'carrot'"
    );
    assert.equal(afterStock.rows[0].reserved_qty, initialReserved);
    const released = await pool.query('SELECT booked_count FROM public.delivery_slot_capacities WHERE id=$1', [booked.rows[0].id]);
    assert.equal(released.rows[0].booked_count, 0);
  });
});

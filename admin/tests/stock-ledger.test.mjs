import { isolatedTestDatabase } from './database-target.mjs';
import { describe, it, before, after } from 'node:test';
import assert from 'node:assert/strict';
import { once } from 'node:events';
import { randomUUID } from 'node:crypto';
import { createPool, withTransaction } from '../server/db.mjs';
import {
  reserveOnlineStock,
  recordCounterQuickSale,
  handoverOrderStock,
  releaseOrQuarantineOrderStock,
} from '../server/stock-ledger.mjs';
import { createApp } from '../server/app.mjs';

const isolatedDatabase = isolatedTestDatabase();
describe('Konni Mart v3 Central Stock Ledger & API v1 on Supabase', {skip: !isolatedDatabase}, () => {
  let pool;
  let server;
  let baseUrl;
  const testBranchId = 'test-branch-pilot';
  const testSkuId = 'test-stock-' + randomUUID();

  before(async () => {
    pool = createPool(isolatedDatabase);
    const app = createApp(pool);
    server = app.listen(0);
    if (!server.listening) await once(server, 'listening');
    const addr = server.address();
    baseUrl = `http://127.0.0.1:${addr.port}`;

    // Clean any leftover test fixtures & create isolated test branch
    await pool.query(`DELETE FROM public.stock_movements WHERE branch_id = $1`, [testBranchId]);
    await pool.query(`DELETE FROM public.branches WHERE id = $1`, [testBranchId]);
    await pool.query(
      `INSERT INTO public.branches (id, code, name, address, support_phone, active)
       VALUES ($1, 'KM-TEST-99', 'Chi nhánh Kiểm thử Tự động', 'Quận 7', '0900000000', true)`,
      [testBranchId]
    );
    await pool.query(
      `INSERT INTO public.products(id,sku_code,category_id,name,unit_label,base_price_vnd,compare_at_price_vnd,image_url)
       VALUES($1,$1,'mom-baby','Sữa kiểm thử tìm kiếm','1 hộp',62000,62000,'')`, [testSkuId]);
    await pool.query('INSERT INTO public.branch_products(branch_id,product_id,on_hand_qty) VALUES($1,$2,2)', [testBranchId,testSkuId]);
  });

  after(async () => {
    if (server) {
      await new Promise((resolve) => server.close(resolve));
    }
    if (pool) {
      await pool.query(`DELETE FROM public.stock_movements WHERE branch_id = $1`, [testBranchId]);
      await pool.query(`DELETE FROM public.branches WHERE id = $1`, [testBranchId]);
      await pool.query('DELETE FROM public.products WHERE id=$1',[testSkuId]);
      await pool.end();
    }
  });

  it('serves /api/v1/system/health, /api/v1/catalog, and accent-insensitive /api/v1/products/suggest', async () => {
    const healthRes = await fetch(`${baseUrl}/api/v1/system/health`);
    assert.equal(healthRes.status, 200);
    const health = await healthRes.json();
    assert.equal(health.ok, true);
    assert.equal(health.database.total_tables, health.database.rls_tables);

    const catRes = await fetch(`${baseUrl}/api/v1/catalog?branch_id=${testBranchId}`);
    assert.equal(catRes.status, 200);
    const cat = await catRes.json();
    assert.equal(cat.branch.id, testBranchId);
    assert.ok(cat.products.some(p=>p.id===testSkuId));

    // Accent-insensitive search uses only an isolated fixture, not store merchandise.
    const sugRes = await fetch(`${baseUrl}/api/v1/products/suggest?q=sua&branch_id=${testBranchId}`);
    assert.equal(sugRes.status, 200);
    const sug = await sugRes.json();
    assert.ok(sug.items.some(p=>p.id===testSkuId));
  });

  it('Acceptance Case #1: Counter and Mini App racing for the LAST 1 item -> exactly 1 wins, stock never negative', async () => {
    await pool.query(
      `INSERT INTO public.branch_products (branch_id, product_id, regular_price_vnd, on_hand_qty, reserved_qty, quarantined_qty)
       VALUES ($1, $2, 62000, 1, 0, 0)
       ON CONFLICT (branch_id, product_id)
       DO UPDATE SET on_hand_qty = 1, reserved_qty = 0, quarantined_qty = 0, online_buffer_qty = 0`,
      [testBranchId, testSkuId]
    );

    const outcomes = await Promise.allSettled([
      withTransaction(pool, (client) =>
        reserveOnlineStock(client, {
          branchId: testBranchId,
          items: [{ productId: testSkuId, qty: 1 }],
          orderId: 'KM261201-RACE01',
        })
      ),
      withTransaction(pool, (client) =>
        recordCounterQuickSale(client, {
          branchId: testBranchId,
          items: [{ productId: testSkuId, qty: 1 }],
          saleId: 'POS-RACE-01',
        })
      ),
    ]);

    const fulfilled = outcomes.filter((o) => o.status === 'fulfilled');
    const rejected = outcomes.filter((o) => o.status === 'rejected');

    assert.equal(fulfilled.length, 1, 'Exactly one channel must succeed');
    assert.equal(rejected.length, 1, 'The losing channel must fail cleanly');
    assert.equal(rejected[0].reason.code, 'INSUFFICIENT_STOCK');

    const { rows } = await pool.query(
      `SELECT on_hand_qty, reserved_qty, quarantined_qty, available_qty
       FROM public.branch_products
       WHERE branch_id = $1 AND product_id = $2`,
      [testBranchId, testSkuId]
    );
    assert.equal(rows[0].available_qty, 0);
    assert.ok(rows[0].on_hand_qty >= 0);
  });

  it('Verifies exact Stock Lifecycle: Reserve -> Handover AND Picked-Chilled Cancel -> Quarantine & Idempotent Release', async () => {
    // Reset to exact Policy Section 2 example: on_hand = 10, reserved = 0, available = 10
    await pool.query(`DELETE FROM public.stock_movements WHERE branch_id = $1`, [testBranchId]);
    await pool.query(
      `UPDATE public.branch_products
       SET on_hand_qty = 10, reserved_qty = 0, quarantined_qty = 0, online_buffer_qty = 0
       WHERE branch_id = $1 AND product_id = $2`,
      [testBranchId, testSkuId]
    );

    // 1. Reserve 2 -> on_hand=10, reserved=2, available=8
    const res1 = await withTransaction(pool, (client) =>
      reserveOnlineStock(client, {
        branchId: testBranchId,
        items: [{ productId: testSkuId, qty: 2 }],
        orderId: 'KM261201-LIFE01',
      })
    );
    assert.equal(res1[0].on_hand_qty, 10);
    assert.equal(res1[0].reserved_qty, 2);
    assert.equal(res1[0].available_qty, 8);

    // 2. Handover 2 -> on_hand=8, reserved=0, available=8 (exact example from spec!)
    const ho1 = await withTransaction(pool, (client) =>
      handoverOrderStock(client, {
        branchId: testBranchId,
        lines: [{ productId: testSkuId, reservedHeldQty: 2, fulfilledQty: 2 }],
        orderId: 'KM261201-LIFE01',
        referenceId: 'SHP-01',
      })
    );
    assert.equal(ho1[0].on_hand_qty, 8);
    assert.equal(ho1[0].reserved_qty, 0);
    assert.equal(ho1[0].available_qty, 8);

    // 3. Another order reserves 2 chilled cartons, gets picked, then cancelled -> moves to quarantine!
    await withTransaction(pool, (client) =>
      reserveOnlineStock(client, {
        branchId: testBranchId,
        items: [{ productId: testSkuId, qty: 2 }],
        orderId: 'KM261201-COLD02',
      })
    );

    const cancel1 = await withTransaction(pool, (client) =>
      releaseOrQuarantineOrderStock(client, {
        branchId: testBranchId,
        lines: [{ productId: testSkuId, qty: 2, disposition: 'quarantine' }],
        orderId: 'KM261201-COLD02',
      })
    );
    assert.equal(cancel1[0].on_hand_qty, 8);
    assert.equal(cancel1[0].reserved_qty, 0);
    assert.equal(cancel1[0].quarantined_qty, 2);
    assert.equal(cancel1[0].available_qty, 6); // Stays 6 until warehouse inspects cold chain!

    // 4. Replaying cancel release a second time must be a no-op!
    const cancel2 = await withTransaction(pool, (client) =>
      releaseOrQuarantineOrderStock(client, {
        branchId: testBranchId,
        lines: [{ productId: testSkuId, qty: 2, disposition: 'quarantine' }],
        orderId: 'KM261201-COLD02',
      })
    );
    assert.equal(cancel2[0].idempotentReplay, true);
  });
});

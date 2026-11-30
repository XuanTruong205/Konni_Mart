export class DomainError extends Error {
  constructor(code, message, status = 409, details = null) {
    super(message);
    this.name = 'DomainError';
    this.code = code;
    this.status = status;
    this.details = details;
  }
}

function normalizeSortedItems(items) {
  const map = new Map();
  for (const item of items) {
    if (!item?.productId || !Number.isInteger(item.qty) || item.qty <= 0) {
      throw new DomainError('INVALID_ITEM_QTY', 'Số lượng sản phẩm phải là số nguyên dương.', 400);
    }
    map.set(item.productId, (map.get(item.productId) || 0) + item.qty);
  }
  return [...map.entries()]
    .sort(([a], [b]) => a.localeCompare(b))
    .map(([productId, qty]) => ({ productId, qty }));
}

async function lockBranchProducts(client, branchId, productIds) {
  const { rows } = await client.query(
    `SELECT *
     FROM public.branch_products
     WHERE branch_id = $1 AND product_id = ANY($2::text[])
     ORDER BY product_id ASC
     FOR UPDATE`,
    [branchId, productIds]
  );
  const byId = new Map(rows.map((r) => [r.product_id, r]));
  for (const pid of productIds) {
    if (!byId.has(pid)) {
      throw new DomainError('SKU_NOT_IN_BRANCH', `Sản phẩm ${pid} không có tại chi nhánh ${branchId}.`, 404);
    }
  }
  return byId;
}

/**
 * Reserve stock on Mini App / Web order commit (Policy 1 & 2).
 * Locks rows in product_id ASC order to eliminate deadlocks.
 */
export async function reserveOnlineStock(
  client,
  { branchId, items, orderId, actorLabel = 'customer_commit' }
) {
  const normalized = normalizeSortedItems(items);
  const byId = await lockBranchProducts(
    client,
    branchId,
    normalized.map((i) => i.productId)
  );

  const shortages = [];
  for (const { productId, qty } of normalized) {
    const row = byId.get(productId);
    if (!row.is_selling) {
      shortages.push({ productId, requestedQty: qty, availableQty: 0, reason: 'NOT_SELLING' });
      continue;
    }
    let allowedOnline = row.online_available_qty;
    if (row.allocation_mode === 'channel_split' && row.online_pool_cap_qty !== null) {
      const remainingPool = Math.max(row.online_pool_cap_qty - row.online_pool_used_qty, 0);
      allowedOnline = Math.min(allowedOnline, remainingPool);
    }
    if (allowedOnline < qty) {
      shortages.push({
        productId,
        requestedQty: qty,
        availableQty: allowedOnline,
        reason: 'INSUFFICIENT_STOCK',
      });
    }
  }

  if (shortages.length > 0) {
    throw new DomainError(
      'INSUFFICIENT_STOCK',
      'Một hoặc nhiều sản phẩm không đủ tồn khả dụng.',
      409,
      { shortages }
    );
  }

  const results = [];
  for (const { productId, qty } of normalized) {
    const idemKey = `order:${orderId}:sku:${productId}:reserve`;
    const dup = await client.query(
      'SELECT id FROM public.stock_movements WHERE idempotency_key = $1',
      [idemKey]
    );
    if (dup.rowCount > 0) continue;

    const updated = await client.query(
      `UPDATE public.branch_products
       SET reserved_qty = reserved_qty + $3,
           online_pool_used_qty = CASE
             WHEN allocation_mode = 'channel_split' THEN online_pool_used_qty + $3
             ELSE online_pool_used_qty
           END,
           updated_at = now()
       WHERE branch_id = $1 AND product_id = $2
       RETURNING on_hand_qty, reserved_qty, quarantined_qty, available_qty`,
      [branchId, productId, qty]
    );
    const st = updated.rows[0];

    await client.query(
      `INSERT INTO public.stock_movements (
         idempotency_key, branch_id, product_id, bucket, movement_type,
         qty_delta, on_hand_after, reserved_after, quarantined_after, available_after,
         reference_type, reference_id, reason, actor_label
       ) VALUES ($1, $2, $3, 'reserved', 'order_reserve', $4, $5, $6, $7, $8, 'order', $9, 'Giữ hàng khi chốt đơn', $10)`,
      [
        idemKey,
        branchId,
        productId,
        qty,
        st.on_hand_qty,
        st.reserved_qty,
        st.quarantined_qty,
        st.available_qty,
        orderId,
        actorLabel,
      ]
    );
    results.push({ productId, reservedQty: qty, ...st });
  }
  return results;
}

/**
 * Counter quick sale (Policy 1 & 7): competes fairly on the same central stock row lock.
 */
export async function recordCounterQuickSale(
  client,
  { branchId, items, saleId, actorStaffId = null, actorLabel = 'counter_cashier' }
) {
  const normalized = normalizeSortedItems(items);
  const byId = await lockBranchProducts(
    client,
    branchId,
    normalized.map((i) => i.productId)
  );

  const shortages = [];
  for (const { productId, qty } of normalized) {
    const row = byId.get(productId);
    let counterAvailable = row.available_qty;
    if (row.allocation_mode === 'channel_split' && row.online_pool_cap_qty !== null) {
      const protectedOnlinePool = Math.max(row.online_pool_cap_qty - row.online_pool_used_qty, 0);
      counterAvailable = Math.max(counterAvailable - protectedOnlinePool, 0);
    }
    if (counterAvailable < qty) {
      shortages.push({
        productId,
        requestedQty: qty,
        availableQty: counterAvailable,
        reason: 'INSUFFICIENT_STOCK',
      });
    }
  }

  if (shortages.length > 0) {
    throw new DomainError(
      'INSUFFICIENT_STOCK',
      'Không đủ tồn khả dụng tại quầy.',
      409,
      { shortages }
    );
  }

  const results = [];
  for (const { productId, qty } of normalized) {
    const idemKey = `counter_sale:${saleId}:sku:${productId}`;
    const dup = await client.query(
      'SELECT id FROM public.stock_movements WHERE idempotency_key = $1',
      [idemKey]
    );
    if (dup.rowCount > 0) continue;

    const updated = await client.query(
      `UPDATE public.branch_products
       SET on_hand_qty = on_hand_qty - $3,
           updated_at = now()
       WHERE branch_id = $1 AND product_id = $2
       RETURNING on_hand_qty, reserved_qty, quarantined_qty, available_qty`,
      [branchId, productId, qty]
    );
    const st = updated.rows[0];

    await client.query(
      `INSERT INTO public.stock_movements (
         idempotency_key, branch_id, product_id, bucket, movement_type,
         qty_delta, on_hand_after, reserved_after, quarantined_after, available_after,
         reference_type, reference_id, reason, actor_staff_id, actor_label
       ) VALUES ($1, $2, $3, 'on_hand', 'counter_sale', $4, $5, $6, $7, $8, 'counter_sale', $9, 'Bán lẻ trực tiếp tại quầy', $10, $11)`,
      [
        idemKey,
        branchId,
        productId,
        -qty,
        st.on_hand_qty,
        st.reserved_qty,
        st.quarantined_qty,
        st.available_qty,
        saleId,
        actorStaffId,
        actorLabel,
      ]
    );
    results.push({ productId, soldQty: qty, ...st });
  }
  return results;
}

/**
 * Handover to shipper or customer pickup (Policy 2):
 * Moves reserved stock to outbound (on_hand -= fulfilledQty, reserved -= reservedHeldQty).
 * Example: on_hand=10, reserved=2, available=8 -> handover 2 -> on_hand=8, reserved=0, available=8.
 */
export async function handoverOrderStock(
  client,
  { branchId, lines, orderId, referenceId, actorStaffId = null, actorLabel = 'staff_handover' }
) {
  const sorted = [...lines].sort((a, b) => a.productId.localeCompare(b.productId));
  await lockBranchProducts(
    client,
    branchId,
    sorted.map((l) => l.productId)
  );

  const results = [];
  for (const line of sorted) {
    const { productId, reservedHeldQty, fulfilledQty } = line;
    const idemKey = `order:${orderId}:ref:${referenceId}:sku:${productId}:handover`;
    const dup = await client.query(
      'SELECT id FROM public.stock_movements WHERE idempotency_key = $1',
      [idemKey]
    );
    if (dup.rowCount > 0) continue;

    if (fulfilledQty > reservedHeldQty) {
      throw new DomainError('FULFILLED_EXCEEDS_RESERVED', 'Lượng xuất vượt quá lượng đã giữ.', 409);
    }

    const unusedReserved = reservedHeldQty - fulfilledQty;
    const updated = await client.query(
      `UPDATE public.branch_products
       SET on_hand_qty = on_hand_qty - $3,
           reserved_qty = reserved_qty - $4,
           online_pool_used_qty = CASE
             WHEN allocation_mode = 'channel_split' THEN GREATEST(online_pool_used_qty - $5, 0)
             ELSE online_pool_used_qty
           END,
           updated_at = now()
       WHERE branch_id = $1 AND product_id = $2
       RETURNING on_hand_qty, reserved_qty, quarantined_qty, available_qty`,
      [branchId, productId, fulfilledQty, reservedHeldQty, unusedReserved]
    );
    const st = updated.rows[0];

    await client.query(
      `INSERT INTO public.stock_movements (
         idempotency_key, branch_id, product_id, bucket, movement_type,
         qty_delta, on_hand_after, reserved_after, quarantined_after, available_after,
         reference_type, reference_id, reason, actor_staff_id, actor_label
       ) VALUES ($1, $2, $3, 'on_hand', 'order_handover', $4, $5, $6, $7, $8, 'shipment', $9, 'Bàn giao xuất kho đơn hàng', $10, $11)`,
      [
        idemKey,
        branchId,
        productId,
        -fulfilledQty,
        st.on_hand_qty,
        st.reserved_qty,
        st.quarantined_qty,
        st.available_qty,
        referenceId,
        actorStaffId,
        actorLabel,
      ]
    );
    results.push({ productId, ...st });
  }
  return results;
}

/**
 * Cancel / release stock with line disposition (Policy 2 & 5):
 * - 'restock_sellable': unpicked or intact dry goods -> reserved -= qty (returns to available_qty)
 * - 'quarantine': chilled/frozen/weighed items already pulled -> reserved -= qty, quarantined += qty
 *   (keeps available_qty unchanged until warehouse inspects!)
 */
export async function releaseOrQuarantineOrderStock(
  client,
  { branchId, lines, orderId, actorStaffId = null, actorLabel = 'order_cancel' }
) {
  const sorted = [...lines].sort((a, b) => a.productId.localeCompare(b.productId));
  await lockBranchProducts(
    client,
    branchId,
    sorted.map((l) => l.productId)
  );

  const results = [];
  for (const line of sorted) {
    const { productId, qty, disposition = 'restock_sellable' } = line;
    const idemKey = `order:${orderId}:sku:${productId}:cancel_release`;
    const dup = await client.query(
      'SELECT id FROM public.stock_movements WHERE idempotency_key = $1',
      [idemKey]
    );
    if (dup.rowCount > 0) {
      results.push({ productId, idempotentReplay: true });
      continue;
    }

    const quarantineAdd = disposition === 'quarantine' ? qty : 0;
    const poolRelease = disposition === 'restock_sellable' ? qty : 0;

    const updated = await client.query(
      `UPDATE public.branch_products
       SET reserved_qty = reserved_qty - $3,
           quarantined_qty = quarantined_qty + $4,
           online_pool_used_qty = CASE
             WHEN allocation_mode = 'channel_split' THEN GREATEST(online_pool_used_qty - $5, 0)
             ELSE online_pool_used_qty
           END,
           updated_at = now()
       WHERE branch_id = $1 AND product_id = $2
       RETURNING on_hand_qty, reserved_qty, quarantined_qty, available_qty`,
      [branchId, productId, qty, quarantineAdd, poolRelease]
    );
    const st = updated.rows[0];

    await client.query(
      `INSERT INTO public.stock_movements (
         idempotency_key, branch_id, product_id, bucket, movement_type,
         qty_delta, on_hand_after, reserved_after, quarantined_after, available_after,
         reference_type, reference_id, reason, actor_staff_id, actor_label
       ) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, 'order', $11, $12, $13, $14)`,
      [
        idemKey,
        branchId,
        productId,
        disposition === 'quarantine' ? 'quarantined' : 'reserved',
        disposition === 'quarantine' ? 'cancel_to_quarantine' : 'order_release',
        disposition === 'quarantine' ? qty : -qty,
        st.on_hand_qty,
        st.reserved_qty,
        st.quarantined_qty,
        st.available_qty,
        orderId,
        disposition === 'quarantine'
          ? 'Hủy đơn đã soạn: chuyển cách ly chờ kiểm tra bảo quản'
          : 'Hủy đơn chưa soạn: nhả tồn giữ một lần',
        actorStaffId,
        actorLabel,
      ]
    );
    results.push({ productId, idempotentReplay: false, ...st });
  }
  return results;
}

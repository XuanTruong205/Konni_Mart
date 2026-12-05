import { randomBytes, randomUUID, scrypt } from 'node:crypto';
import { promisify } from 'node:util';
import { withTransaction } from './db.mjs';

const scryptAsync = promisify(scrypt);
import {
  DomainError,
  handoverOrderStock,
  releaseOrQuarantineOrderStock,
} from './stock-ledger.mjs';
import { releaseDeliverySlot } from './delivery.mjs';
import { loadFormattedOrder } from './storefront.mjs';

function requireSingleBranch(branchId) {
  if (!branchId || branchId === 'all') {
    throw new DomainError('SELECT_BRANCH', 'Vui lòng chọn một chi nhánh cụ thể để thao tác.', 400);
  }
}

function slugifyVi(raw) {
  return String(raw || '')
    .normalize('NFD')
    .replace(/\p{M}/gu, '')
    .replace(/[đĐ]/g, 'd')
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, '-')
    .replace(/^-+|-+$/g, '')
    .slice(0, 48);
}

function normalizeImageUrlInput(raw) {
  const value = String(raw || '').trim();
  if (!value) return '';
  if (value.length > 400_000) {
    throw new DomainError('IMAGE_TOO_LARGE', 'Ảnh vượt quá kích thước cho phép (~300 KB). Hãy chọn ảnh nhẹ hơn.', 400);
  }
  const allowed =
    /^https?:\/\//i.test(value) ||
    value.startsWith('/') ||
    /^data:image\/(webp|jpeg|jpg|png|gif);base64,[A-Za-z0-9+/=]+$/i.test(value);
  if (!allowed) {
    throw new DomainError('INVALID_IMAGE_URL', 'Đường dẫn ảnh không hợp lệ (hỗ trợ tải ảnh từ máy hoặc link http/https).', 400);
  }
  return value;
}

function normalizeProductTags(raw) {
  const list = Array.isArray(raw)
    ? raw
    : typeof raw === 'string'
      ? raw.split(',')
      : [];
  const cleaned = [];
  const seen = new Set();
  for (const item of list) {
    const t = String(item || '').trim().slice(0, 32);
    if (t && !seen.has(t.toLowerCase())) {
      seen.add(t.toLowerCase());
      cleaned.push(t);
    }
    if (cleaned.length >= 8) break;
  }
  return cleaned;
}

function assertVersion(order, expectedVersion) {
  if (expectedVersion != null) {
    const exp = Number(expectedVersion);
    if (!Number.isSafeInteger(exp) || exp < 1) {
      throw new DomainError('INVALID_ORDER_VERSION', 'Phiên bản đơn hàng không hợp lệ.', 400);
    }
    if (order.version !== exp) {
      throw new DomainError(
        'VERSION_CONFLICT',
        'Đơn hàng vừa được nhân viên khác hoặc khách hàng cập nhật. Vui lòng tải lại.',
        409,
        { current: { id: order.id, order_status: order.order_status, fulfillment_status: order.fulfillment_status, payment_status: order.payment_status, version: order.version } }
      );
    }
  }
}

export function mountAdminOps(router, pool, requireBranch, handler, audit) {
  // 1. Full Order Detail for Admin Drawer (syncs 3-Truths, items, confirmations, tickets, returns)
  router.get(
    '/orders/:id/detail',
    requireBranch(['owner', 'branch_manager', 'picker', 'warehouse', 'shipper', 'cskh', 'accountant']),
    handler(async (req, res) => {
      requireSingleBranch(req.branchId);
      const order = await loadFormattedOrder(pool, req.params.id);
      if (order.branchId !== req.branchId) {
        throw new DomainError('ORDER_NOT_FOUND', 'Đơn hàng không thuộc chi nhánh đang chọn.', 404);
      }
      res.json(order);
    })
  );

  // 2. Start Picking: confirmed + unassigned -> picking
  router.post(
    '/orders/:id/start-picking',
    requireBranch(['owner', 'branch_manager', 'picker', 'warehouse']),
    handler(async (req, res) => {
      requireSingleBranch(req.branchId);
      const updated = await withTransaction(pool, async (db) => {
        const { rows: [before] } = await db.query(
          'SELECT * FROM public.orders WHERE id = $1 AND branch_id = $2 FOR UPDATE',
          [req.params.id, req.branchId]
        );
        if (!before) throw new DomainError('ORDER_NOT_FOUND', 'Không tìm thấy đơn hàng.', 404);
        assertVersion(before, req.body?.expectedVersion);

        if (before.order_status === 'cancelled' || before.order_status === 'completed') {
          throw new DomainError('INVALID_STAGE', 'Đơn hàng đã kết thúc, không thể soạn hàng.', 409);
        }
        if (!['unassigned', 'picking'].includes(before.fulfillment_status)) {
          throw new DomainError('INVALID_STAGE', 'Trạng thái hiện tại không thể chuyển sang đang soạn.', 409);
        }

        const nextOrderStatus = before.order_status === 'pending' ? 'confirmed' : before.order_status;
        const { rows: [after] } = await db.query(
          `UPDATE public.orders
           SET order_status = $1,
               fulfillment_status = 'picking',
               assigned_picker_id = $2,
               confirmed_at = COALESCE(confirmed_at, now()),
               version = version + 1,
               updated_at = now()
           WHERE id = $3
           RETURNING id, order_status, fulfillment_status, payment_status, version`,
          [nextOrderStatus, req.staff.id, before.id]
        );

        await db.query(
          `INSERT INTO public.order_status_history (
             order_id, from_order_status, to_order_status,
             from_fulfillment_status, to_fulfillment_status,
             actor_type, actor_staff_id, actor_label, reason
           ) VALUES ($1, $2, $3, $4, 'picking', 'staff', $5, $6, 'Bắt đầu nhặt & cân hàng tại kho')`,
          [before.id, before.order_status, nextOrderStatus, before.fulfillment_status, req.staff.id, req.staff.full_name]
        );

        await audit(db, req.staff, 'order.start_picking', 'order', before.id, 'Bắt đầu soạn hàng',
          { order_status: before.order_status, fulfillment_status: before.fulfillment_status }, after, req.branchId);
        return after;
      });
      res.json(updated);
    })
  );

  // 3. Propose Weight / Substitution Confirmation to Customer App
  router.post(
    '/orders/:id/propose-confirmation',
    requireBranch(['owner', 'branch_manager', 'picker', 'cskh']),
    handler(async (req, res) => {
      requireSingleBranch(req.branchId);
      const { orderItemId, confirmationType = 'weight_variance', actualGrams, proposedUnitPriceVnd, proposedQty, note = '' } = req.body ?? {};
      if (!['weight_variance', 'substitution', 'reschedule_slot'].includes(confirmationType)) {
        throw new DomainError('INVALID_CONFIRMATION_TYPE', 'Loại yêu cầu xác nhận không hợp lệ.', 400);
      }

      const result = await withTransaction(pool, async (db) => {
        const { rows: [order] } = await db.query(
          'SELECT * FROM public.orders WHERE id = $1 AND branch_id = $2 FOR UPDATE',
          [req.params.id, req.branchId]
        );
        if (!order) throw new DomainError('ORDER_NOT_FOUND', 'Không tìm thấy đơn hàng.', 404);
        assertVersion(order, req.body?.expectedVersion);

        let targetItem = null;
        let proposedPayable = order.final_payable_vnd;
        const payload = { note: String(note || '') };

        if (orderItemId) {
          const { rows: [item] } = await db.query(
            'SELECT * FROM public.order_items WHERE id = $1 AND order_id = $2 FOR UPDATE',
            [orderItemId, order.id]
          );
          if (!item) throw new DomainError('ITEM_NOT_FOUND', 'Không tìm thấy dòng sản phẩm.', 404);
          targetItem = item;

          if (confirmationType === 'weight_variance') {
            const grams = Number(actualGrams);
            if (!Number.isInteger(grams) || grams <= 0) {
              throw new DomainError('INVALID_GRAMS', 'Nhập khối lượng thực cân (gram) hợp lệ.', 400);
            }
            const newLineVnd = Math.round(((item.agreed_price_per_kg_vnd || 0) * grams) / 1000);
            proposedPayable = Math.max(order.final_payable_vnd - item.fulfilled_line_total_vnd + newLineVnd, 0);
            payload.actualGrams = grams;
            payload.productName = item.product_name_snapshot;
          } else if (confirmationType === 'substitution') {
            const unitVnd = Number(proposedUnitPriceVnd ?? item.agreed_unit_price_vnd);
            const qty = Number(proposedQty ?? item.ordered_qty);
            const newLineVnd = Math.max(0, Math.round(unitVnd * qty));
            proposedPayable = Math.max(order.final_payable_vnd - item.fulfilled_line_total_vnd + newLineVnd, 0);
            payload.proposedUnitPriceVnd = unitVnd;
            payload.proposedQty = qty;
            payload.productName = item.product_name_snapshot;
          }

          await db.query(
            `UPDATE public.order_items
             SET shortage_resolution = 'pending_resolution',
                 line_status = 'awaiting_customer'
             WHERE id = $1`,
            [item.id]
          );
        }

        const { rows: [conf] } = await db.query(
          `INSERT INTO public.order_customer_confirmations (
             order_id, order_item_id, confirmation_type, proposal_payload,
             previous_payable_vnd, proposed_payable_vnd, fallback_action,
             status, expires_at, created_by
           ) VALUES ($1, $2, $3, $4::jsonb, $5, $6, $7, 'pending', now() + interval '10 minutes', $8)
           RETURNING *`,
          [
            order.id,
            targetItem?.id ?? null,
            confirmationType,
            JSON.stringify(payload),
            order.final_payable_vnd,
            proposedPayable,
            order.default_oos_action || 'remove_item',
            req.staff.id,
          ]
        );

        const { rows: [after] } = await db.query(
          `UPDATE public.orders
           SET fulfillment_status = 'awaiting_customer',
               version = version + 1,
               updated_at = now()
           WHERE id = $1
           RETURNING id, order_status, fulfillment_status, payment_status, version`,
          [order.id]
        );

        await audit(db, req.staff, 'order.propose_confirmation', 'order', order.id, 'Gửi xác nhận thay đổi sang App khách', null, { confirmationId: conf.id }, req.branchId);
        return { order: after, confirmation: conf };
      });

      res.status(201).json(result);
    })
  );

  // 4. Pack Order: blocks if any item still awaiting customer / pending_resolution (AGENTS.md Hard Rule)
  router.post(
    '/orders/:id/pack',
    requireBranch(['owner', 'branch_manager', 'picker', 'warehouse']),
    handler(async (req, res) => {
      requireSingleBranch(req.branchId);
      const updated = await withTransaction(pool, async (db) => {
        const { rows: [before] } = await db.query(
          'SELECT * FROM public.orders WHERE id = $1 AND branch_id = $2 FOR UPDATE',
          [req.params.id, req.branchId]
        );
        if (!before) throw new DomainError('ORDER_NOT_FOUND', 'Không tìm thấy đơn hàng.', 404);
        assertVersion(before, req.body?.expectedVersion);

        if (before.order_status !== 'confirmed') {
          throw new DomainError('INVALID_STAGE', 'Đơn phải được xác nhận tiếp nhận trước khi đóng gói.', 409);
        }
        if (!['picking', 'unassigned'].includes(before.fulfillment_status)) {
          throw new DomainError('INVALID_STAGE', 'Đơn không ở trạng thái có thể đóng gói.', 409);
        }

        const pendingLines = await db.query(
          `SELECT 1 FROM public.order_items
           WHERE order_id = $1 AND (shortage_resolution = 'pending_resolution' OR line_status = 'awaiting_customer')`,
          [before.id]
        );
        const pendingConfs = await db.query(
          `SELECT 1 FROM public.order_customer_confirmations
           WHERE order_id = $1 AND status = 'pending'`,
          [before.id]
        );
        if (pendingLines.rowCount > 0 || pendingConfs.rowCount > 0) {
          throw new DomainError(
            'PENDING_CUSTOMER_CONFIRMATION',
            'Chặn đóng gói: Đơn còn dòng hàng chờ khách xác nhận thay thế hoặc lệch cân ký.',
            409
          );
        }

        await db.query(
          `UPDATE public.order_items
           SET line_status = CASE WHEN fulfilled_qty = 0 THEN 'removed' ELSE 'picked_full' END
           WHERE order_id = $1 AND line_status = 'pending'`,
          [before.id]
        );

        const { rows: [after] } = await db.query(
          `UPDATE public.orders
           SET fulfillment_status = 'packed',
               packed_at = now(),
               version = version + 1,
               updated_at = now()
           WHERE id = $1
           RETURNING id, order_status, fulfillment_status, payment_status, version`,
          [before.id]
        );

        await db.query(
          `INSERT INTO public.order_status_history (
             order_id, from_order_status, to_order_status,
             from_fulfillment_status, to_fulfillment_status,
             actor_type, actor_staff_id, actor_label, reason
           ) VALUES ($1, $2, $2, $3, 'packed', 'staff', $4, $5, 'Đã đóng gói và niêm phong túi hàng')`,
          [before.id, before.order_status, before.fulfillment_status, req.staff.id, req.staff.full_name]
        );

        await audit(db, req.staff, 'order.pack', 'order', before.id, 'Đóng gói hoàn tất',
          { fulfillment_status: before.fulfillment_status }, after, req.branchId);
        return after;
      });
      res.json(updated);
    })
  );

  // 5. Dispatch / Handover Order: deducts central stock via handoverOrderStock & creates delivery_shipments
  router.post(
    '/orders/:id/dispatch',
    requireBranch(['owner', 'branch_manager', 'warehouse', 'shipper']),
    handler(async (req, res) => {
      requireSingleBranch(req.branchId);
      const shipperName = String(req.body?.shipperName || req.staff.full_name || 'Shipper Konni Mart').trim();
      const shipperPhone = String(req.body?.shipperPhone || '0909888777').trim();

      const updated = await withTransaction(pool, async (db) => {
        const { rows: [before] } = await db.query(
          'SELECT * FROM public.orders WHERE id = $1 AND branch_id = $2 FOR UPDATE',
          [req.params.id, req.branchId]
        );
        if (!before) throw new DomainError('ORDER_NOT_FOUND', 'Không tìm thấy đơn hàng.', 404);
        assertVersion(before, req.body?.expectedVersion);

        if (before.order_status !== 'confirmed' || !['packed', 'picking'].includes(before.fulfillment_status)) {
          throw new DomainError('INVALID_STAGE', 'Đơn cần được đóng gói trước khi bàn giao xuất kho.', 409);
        }

        const { rows: items } = await db.query(
          'SELECT * FROM public.order_items WHERE order_id = $1 ORDER BY line_no ASC FOR UPDATE',
          [before.id]
        );

        const shipmentId = `SHP-${before.id}-1`;
        const stockLines = items
          .filter((i) => i.reserved_qty_held > 0)
          .map((i) => ({
            productId: i.product_id,
            reservedHeldQty: i.reserved_qty_held,
            fulfilledQty: Math.min(i.fulfilled_qty, i.reserved_qty_held),
          }));

        if (stockLines.length > 0) {
          await handoverOrderStock(db, {
            branchId: req.branchId,
            lines: stockLines,
            orderId: before.id,
            referenceId: shipmentId,
            actorStaffId: req.staff.id,
            actorLabel: req.staff.email,
          });
          await db.query(
            'UPDATE public.order_items SET reserved_qty_held = 0 WHERE order_id = $1',
            [before.id]
          );
        }

        const codExpected = before.payment_status === 'paid' ? 0 : before.final_payable_vnd;
        const chilledCount = items.some((i) => i.storage_mode === 'chilled') ? 1 : 0;
        const frozenCount = items.some((i) => i.storage_mode === 'frozen') ? 1 : 0;

        await db.query(
          `INSERT INTO public.delivery_shipments (
             id, order_id, shipment_seq, shipment_type, shipper_staff_id,
             shipper_name, shipper_phone, ambient_bags, chilled_bags, frozen_bags,
             cod_expected_vnd, status, handed_over_at
           ) VALUES ($1, $2, 1, 'primary', $3, $4, $5, 1, $6, $7, $8, 'out_for_delivery', now())
           ON CONFLICT (order_id, shipment_seq) DO UPDATE
           SET status = 'out_for_delivery', handed_over_at = now()`,
          [shipmentId, before.id, req.staff.id, shipperName, shipperPhone, chilledCount, frozenCount, codExpected]
        );

        const nextCodStatus = codExpected > 0 ? 'pending_collection' : before.cod_reconciliation_status;
        const { rows: [after] } = await db.query(
          `UPDATE public.orders
           SET fulfillment_status = 'out_for_delivery',
               cod_reconciliation_status = $1,
               packed_at = COALESCE(packed_at, now()),
               version = version + 1,
               updated_at = now()
           WHERE id = $2
           RETURNING id, order_status, fulfillment_status, payment_status, version`,
          [nextCodStatus, before.id]
        );

        await db.query(
          `INSERT INTO public.order_status_history (
             order_id, from_order_status, to_order_status,
             from_fulfillment_status, to_fulfillment_status,
             actor_type, actor_staff_id, actor_label, reason
           ) VALUES ($1, $2, $2, $3, 'out_for_delivery', 'staff', $4, $5, 'Đã xuất kho bàn giao vận chuyển')`,
          [before.id, before.order_status, before.fulfillment_status, req.staff.id, req.staff.full_name]
        );

        await audit(db, req.staff, 'order.dispatch', 'order', before.id, 'Xuất kho bàn giao shipper',
          { fulfillment_status: before.fulfillment_status }, after, req.branchId);
        return after;
      });
      res.json(updated);
    })
  );

  // 6. Complete Delivery & Settle Payment: updates payment_transactions (Overview chart!), shipments, loyalty & order
  router.post(
    '/orders/:id/complete',
    requireBranch(['owner', 'branch_manager', 'shipper', 'accountant', 'cashier']),
    handler(async (req, res) => {
      requireSingleBranch(req.branchId);
      const updated = await withTransaction(pool, async (db) => {
        const { rows: [before] } = await db.query(
          'SELECT * FROM public.orders WHERE id = $1 AND branch_id = $2 FOR UPDATE',
          [req.params.id, req.branchId]
        );
        if (!before) throw new DomainError('ORDER_NOT_FOUND', 'Không tìm thấy đơn hàng.', 404);
        assertVersion(before, req.body?.expectedVersion);

        if (before.order_status === 'cancelled') {
          throw new DomainError('INVALID_STAGE', 'Đơn đã hủy không thể hoàn tất.', 409);
        }
        if (before.order_status === 'completed') {
          return {
            id: before.id,
            order_status: before.order_status,
            fulfillment_status: before.fulfillment_status,
            payment_status: before.payment_status,
            version: before.version,
          };
        }

        // If stock was still held (e.g. counter_pickup completed directly from packed), release via handoverOrderStock
        const { rows: heldItems } = await db.query(
          'SELECT * FROM public.order_items WHERE order_id = $1 AND reserved_qty_held > 0 FOR UPDATE',
          [before.id]
        );
        if (heldItems.length > 0) {
          await handoverOrderStock(db, {
            branchId: req.branchId,
            lines: heldItems.map((i) => ({
              productId: i.product_id,
              reservedHeldQty: i.reserved_qty_held,
              fulfilledQty: Math.min(i.fulfilled_qty, i.reserved_qty_held),
            })),
            orderId: before.id,
            referenceId: `PICKUP-${before.id}`,
            actorStaffId: req.staff.id,
            actorLabel: req.staff.email,
          });
          await db.query('UPDATE public.order_items SET reserved_qty_held = 0 WHERE order_id = $1', [before.id]);
        }

        const dueAmount = Math.max(before.final_payable_vnd - before.paid_total_vnd, 0);
        if (dueAmount > 0) {
          const providerMap = {
            vietqr_sepay: 'sepay_vietqr',
            cod: 'cod',
            zalopay: 'zalopay',
            momo: 'momo',
            counter_cash: 'counter_cash',
            counter_transfer: 'counter_transfer',
          };
          const provider = providerMap[before.payment_method] || 'cod';
          await db.query(
            `INSERT INTO public.payment_transactions (
               order_id, branch_id, provider, idempotency_key, amount_vnd, status, paid_at
             ) VALUES ($1, $2, $3, $4, $5, 'succeeded', now())
             ON CONFLICT (idempotency_key) DO NOTHING`,
            [before.id, req.branchId, provider, `settle:${before.id}:complete`, dueAmount]
          );
        }

        await db.query(
          `UPDATE public.delivery_shipments
           SET status = 'delivered',
               cod_collected_vnd = cod_expected_vnd,
               completed_at = now()
           WHERE order_id = $1 AND status <> 'delivered'`,
          [before.id]
        );

        let pointsEarned = 0;
        if (before.buyer_customer_id && before.final_payable_vnd >= 10000) {
          pointsEarned = Math.floor(before.final_payable_vnd / 10000);
          if (pointsEarned > 0) {
            await db.query(
              `INSERT INTO public.loyalty_accounts (customer_id, points_balance, lifetime_spent_vnd)
               VALUES ($1, $2, $3)
               ON CONFLICT (customer_id) DO UPDATE
               SET points_balance = public.loyalty_accounts.points_balance + EXCLUDED.points_balance,
                   lifetime_spent_vnd = public.loyalty_accounts.lifetime_spent_vnd + EXCLUDED.lifetime_spent_vnd,
                   updated_at = now()`,
              [before.buyer_customer_id, pointsEarned, before.final_payable_vnd]
            );
          }
        }

        const nextCodRec =
          before.payment_method === 'cod' && before.fulfillment_method === 'delivery'
            ? 'collected_unreconciled'
            : before.cod_reconciliation_status;

        const { rows: [after] } = await db.query(
          `UPDATE public.orders
           SET order_status = 'completed',
               fulfillment_status = 'delivered',
               payment_status = 'paid',
               paid_total_vnd = GREATEST(paid_total_vnd, final_payable_vnd),
               cod_reconciliation_status = $1,
               points_awarded = $2,
               actual_delivered_at = now(),
               completed_at = now(),
               version = version + 1,
               updated_at = now()
           WHERE id = $3
           RETURNING id, order_status, fulfillment_status, payment_status, agreed_payable_vnd, version`,
          [nextCodRec, pointsEarned, before.id]
        );

        await db.query(
          `INSERT INTO public.order_status_history (
             order_id, from_order_status, to_order_status,
             from_fulfillment_status, to_fulfillment_status,
             actor_type, actor_staff_id, actor_label, reason
           ) VALUES ($1, $2, 'completed', $3, 'delivered', 'staff', $4, $5, 'Đã giao thành công & xác nhận thu đủ tiền')`,
          [before.id, before.order_status, before.fulfillment_status, req.staff.id, req.staff.full_name]
        );

        await audit(db, req.staff, 'order.complete', 'order', before.id, 'Hoàn tất giao hàng & thu tiền',
          { order_status: before.order_status, payment_status: before.payment_status }, after, req.branchId);
        return after;
      });
      res.json(updated);
    })
  );

  // 7. Store Cancel / Approve Customer Cancel Request (releases or quarantines cold-chain stock!)
  router.post(
    '/orders/:id/cancel',
    requireBranch(['owner', 'branch_manager', 'cskh']),
    handler(async (req, res) => {
      requireSingleBranch(req.branchId);
      const reason = String(req.body?.reason || 'Cửa hàng xác nhận hủy đơn và hoàn tồn kho').trim();

      const updated = await withTransaction(pool, async (db) => {
        const { rows: [before] } = await db.query(
          'SELECT * FROM public.orders WHERE id = $1 AND branch_id = $2 FOR UPDATE',
          [req.params.id, req.branchId]
        );
        if (!before) throw new DomainError('ORDER_NOT_FOUND', 'Không tìm thấy đơn hàng.', 404);
        assertVersion(before, req.body?.expectedVersion);

        if (before.order_status === 'completed') {
          throw new DomainError('CANNOT_CANCEL_COMPLETED', 'Đơn đã hoàn thành hãy xử lý qua phân hệ Đổi trả & Hoàn tiền.', 409);
        }
        if (before.order_status === 'cancelled') {
          return {
            id: before.id,
            order_status: before.order_status,
            fulfillment_status: before.fulfillment_status,
            payment_status: before.payment_status,
            version: before.version,
          };
        }

        const { rows: items } = await db.query(
          'SELECT * FROM public.order_items WHERE order_id = $1 FOR UPDATE',
          [before.id]
        );

        const alreadyPulled = ['picking', 'awaiting_customer', 'packed', 'out_for_delivery'].includes(
          before.fulfillment_status
        );
        const releaseLines = items
          .filter((i) => i.reserved_qty_held > 0)
          .map((i) => ({
            productId: i.product_id,
            qty: i.reserved_qty_held,
            disposition:
              alreadyPulled && (i.storage_mode === 'chilled' || i.storage_mode === 'frozen')
                ? 'quarantine'
                : 'restock_sellable',
          }));

        if (releaseLines.length > 0) {
          await releaseOrQuarantineOrderStock(db, {
            branchId: req.branchId,
            lines: releaseLines,
            orderId: before.id,
            actorStaffId: req.staff.id,
            actorLabel: req.staff.email,
          });
          await db.query('UPDATE public.order_items SET reserved_qty_held = 0 WHERE order_id = $1', [before.id]);
        }

        if (before.slot_capacity_id) {
          await releaseDeliverySlot(db, before.slot_capacity_id);
        }

        await db.query(
          `UPDATE public.order_cancel_requests
           SET status = 'approved_cancelled',
               handled_by = $1,
               resolution_note = $2,
               resolved_at = now()
           WHERE order_id = $3 AND status = 'pending_shift_lead'`,
          [req.staff.id, reason, before.id]
        );

        const nextPayment = before.paid_total_vnd > 0 ? 'refund_pending' : before.payment_status;
        const { rows: [after] } = await db.query(
          `UPDATE public.orders
           SET order_status = 'cancelled',
               payment_status = $1,
               cancel_reason = $2,
               cancelled_by_type = 'staff',
               cancelled_at = now(),
               version = version + 1,
               updated_at = now()
           WHERE id = $3
           RETURNING id, order_status, fulfillment_status, payment_status, version`,
          [nextPayment, reason, before.id]
        );

        await db.query(
          `INSERT INTO public.order_status_history (
             order_id, from_order_status, to_order_status,
             from_fulfillment_status, to_fulfillment_status,
             actor_type, actor_staff_id, actor_label, reason
           ) VALUES ($1, $2, 'cancelled', $3, $3, 'staff', $4, $5, $6)`,
          [before.id, before.order_status, before.fulfillment_status, req.staff.id, req.staff.full_name, reason]
        );

        await audit(db, req.staff, 'order.cancel', 'order', before.id, reason,
          { order_status: before.order_status }, after, req.branchId);
        return after;
      });
      res.json(updated);
    })
  );

  // 8. Catalog Branch Price, Selling Status & Stock Adjustment (Syncs immediately to App /catalog & /checkout/quote)
  router.post(
    '/products/:id/branch-update',
    requireBranch(['owner', 'branch_manager', 'warehouse', 'content_editor', 'accountant']),
    handler(async (req, res) => {
      requireSingleBranch(req.branchId);
      const { regularPriceVnd, promoPriceVnd, isSelling, stockDelta = 0, reason = 'Cập nhật từ Admin' } = req.body ?? {};
      const delta = Number(stockDelta || 0);
      if (!Number.isInteger(delta)) {
        throw new DomainError('INVALID_STOCK_DELTA', 'Biến động tồn kho phải là số nguyên.', 400);
      }

      const updated = await withTransaction(pool, async (db) => {
        const { rows: [before] } = await db.query(
          'SELECT * FROM public.branch_products WHERE branch_id = $1 AND product_id = $2 FOR UPDATE',
          [req.branchId, req.params.id]
        );
        if (!before) throw new DomainError('SKU_NOT_FOUND', 'Không tìm thấy sản phẩm tại chi nhánh.', 404);

        const nextOnHand = before.on_hand_qty + delta;
        if (nextOnHand < before.reserved_qty + before.quarantined_qty) {
          throw new DomainError(
            'NEGATIVE_AVAILABLE_STOCK',
            'Tồn thực tế sau điều chỉnh không được nhỏ hơn lượng đang giữ cho đơn hàng.',
            409
          );
        }

        const nextRegular =
          regularPriceVnd != null && regularPriceVnd !== ''
            ? Math.max(0, Math.round(Number(regularPriceVnd)))
            : before.regular_price_vnd;
        const nextPromo =
          promoPriceVnd === '' || promoPriceVnd === null
            ? null
            : promoPriceVnd != null
              ? Math.max(0, Math.round(Number(promoPriceVnd)))
              : before.promo_price_vnd;
        const nextSelling = typeof isSelling === 'boolean' ? isSelling : before.is_selling;

        const { rows: [after] } = await db.query(
          `UPDATE public.branch_products
           SET regular_price_vnd = $3,
               promo_price_vnd = $4,
               is_selling = $5,
               on_hand_qty = $6,
               price_version = price_version + 1,
               updated_at = now()
           WHERE branch_id = $1 AND product_id = $2
           RETURNING *`,
          [req.branchId, req.params.id, nextRegular, nextPromo, nextSelling, nextOnHand]
        );

        if (delta !== 0) {
          await db.query(
            `INSERT INTO public.stock_movements (
               idempotency_key, branch_id, product_id, bucket, movement_type,
               qty_delta, on_hand_after, reserved_after, quarantined_after, available_after,
               reference_type, reference_id, reason, actor_staff_id, actor_label
             ) VALUES ($1, $2, $3, 'on_hand', $4, $5, $6, $7, $8, $9, 'admin_adjust', $10, $11, $12, $13)`,
            [
              `adj:${req.branchId}:${req.params.id}:${randomUUID()}`,
              req.branchId,
              req.params.id,
              delta > 0 ? 'receipt' : 'adjustment',
              delta,
              after.on_hand_qty,
              after.reserved_qty,
              after.quarantined_qty,
              after.available_qty,
              `ADJ-${Date.now()}`,
              String(reason),
              req.staff.id,
              req.staff.email,
            ]
          );
        }

        await audit(db, req.staff, 'product.branch_update', 'product', req.params.id, String(reason),
          { regular_price_vnd: before.regular_price_vnd, promo_price_vnd: before.promo_price_vnd, on_hand_qty: before.on_hand_qty, is_selling: before.is_selling },
          { regular_price_vnd: after.regular_price_vnd, promo_price_vnd: after.promo_price_vnd, on_hand_qty: after.on_hand_qty, is_selling: after.is_selling },
          req.branchId);
        return after;
      });
      res.json(updated);
    })
  );

  // 9. Support Ticket Status & Resolution (Syncs immediately to App /orders/:id/support)
  router.post(
    '/tickets/:id/status',
    requireBranch(['owner', 'branch_manager', 'cskh']),
    handler(async (req, res) => {
      requireSingleBranch(req.branchId);
      const status = String(req.body?.status || '');
      const resolutionSummary = String(req.body?.resolutionSummary ?? '').trim();
      if (!['open', 'in_progress', 'resolved', 'closed'].includes(status)) {
        throw new DomainError('INVALID_STATUS', 'Trạng thái phiếu hỗ trợ không hợp lệ.', 400);
      }

      const updated = await withTransaction(pool, async (db) => {
        const { rows: [before] } = await db.query(
          'SELECT * FROM public.support_tickets WHERE id = $1 AND branch_id = $2 FOR UPDATE',
          [req.params.id, req.branchId]
        );
        if (!before) throw new DomainError('TICKET_NOT_FOUND', 'Không tìm thấy phiếu hỗ trợ.', 404);

        const { rows: [after] } = await db.query(
          `UPDATE public.support_tickets
           SET status = $1,
               assignee_id = COALESCE(assignee_id, $2),
               resolution_summary = CASE WHEN $3 <> '' THEN $3 ELSE resolution_summary END,
               updated_at = now()
           WHERE id = $4
           RETURNING id, order_id, category, priority, status, resolution_summary`,
          [status, req.staff.id, resolutionSummary, before.id]
        );

        if (resolutionSummary) {
          await db.query(
            `INSERT INTO public.support_ticket_messages (ticket_id, sender_type, sender_staff_id, body)
             VALUES ($1, 'staff', $2, $3)`,
            [before.id, req.staff.id, resolutionSummary]
          );
        }

        if (before.order_id && ['resolved', 'closed'].includes(status)) {
          await db.query(
            `UPDATE public.orders
             SET aftersales_status = CASE WHEN aftersales_status = 'ticket_open' THEN 'resolved' ELSE aftersales_status END,
                 updated_at = now()
             WHERE id = $1`,
            [before.order_id]
          );
        }

        await audit(db, req.staff, 'ticket.update_status', 'support_ticket', before.id, resolutionSummary || status,
          { status: before.status }, after, req.branchId);
        return after;
      });
      res.json(updated);
    })
  );

  // 10. Order Return Review with Dual-Control Approval (> 500.000 VND requires 2 distinct approvers!)
  router.post(
    '/returns/:id/review',
    requireBranch(['owner', 'branch_manager']),
    handler(async (req, res) => {
      requireSingleBranch(req.branchId);
      const decision = String(req.body?.decision || '');
      const note = String(req.body?.note || '').trim();
      if (!['approve', 'reject'].includes(decision)) {
        throw new DomainError('INVALID_DECISION', 'Chọn phê duyệt hoặc từ chối.', 400);
      }

      const updated = await withTransaction(pool, async (db) => {
        const { rows: [ret] } = await db.query(
          `SELECT r.*, o.branch_id, o.paid_total_vnd, o.agreed_payable_vnd
           FROM public.order_returns r
           JOIN public.orders o ON o.id = r.order_id
           WHERE r.id = $1 AND o.branch_id = $2
           FOR UPDATE OF r`,
          [req.params.id, req.branchId]
        );
        if (!ret) throw new DomainError('RETURN_NOT_FOUND', 'Không tìm thấy yêu cầu đổi trả.', 404);
        if (['approved', 'rejected', 'completed'].includes(ret.status)) {
          throw new DomainError('ALREADY_REVIEWED', 'Yêu cầu đổi trả này đã được xử lý.', 409);
        }

        if (decision === 'reject') {
          const { rows: [after] } = await db.query(
            `UPDATE public.order_returns
             SET status = 'rejected',
                 rejection_reason = $1
             WHERE id = $2
             RETURNING id, order_id, return_type, reason_category, approved_refund_vnd, status`,
            [note || 'Chưa đủ điều kiện hoàn trả theo chính sách', ret.id]
          );
          await audit(db, req.staff, 'return.reject', 'order_return', ret.id, note || 'Từ chối đổi trả',
            { status: ret.status }, after, req.branchId);
          return after;
        }

        const refundAmount = Math.max(
          0,
          Number(req.body?.approvedRefundVnd ?? (ret.approved_refund_vnd || ret.paid_total_vnd || ret.agreed_payable_vnd || 0))
        );
        const needsDual = ret.requires_second_approval || refundAmount > 500000;

        if (needsDual && ret.status === 'pending') {
          const { rows: [step1] } = await db.query(
            `UPDATE public.order_returns
             SET status = 'awaiting_second_approver',
                 requires_second_approval = true,
                 approved_refund_vnd = $1,
                 first_approver_id = $2
             WHERE id = $3
             RETURNING id, order_id, return_type, reason_category, approved_refund_vnd, status`,
            [refundAmount, req.staff.id, ret.id]
          );
          await audit(db, req.staff, 'return.approve_step1', 'order_return', ret.id, 'Duyệt cấp 1 — Chờ Owner duyệt kép',
            { status: ret.status }, step1, req.branchId);
          return step1;
        }

        if (needsDual && ret.status === 'awaiting_second_approver') {
          if (!req.staff.is_owner) {
            throw new DomainError('OWNER_REQUIRED', 'Khoản hoàn trên 500.000 ₫ bắt buộc Chủ cửa hàng (Owner) phê duyệt lớp 2.', 403);
          }
          if (ret.first_approver_id === req.staff.id) {
            throw new DomainError('DUAL_CONTROL_SAME_USER', 'Người duyệt lớp 2 phải khác người duyệt lớp 1.', 409);
          }
        }

        const { rows: [approved] } = await db.query(
          `UPDATE public.order_returns
           SET status = 'approved',
               approved_refund_vnd = $1,
               first_approver_id = COALESCE(first_approver_id, $2),
               second_approver_id = CASE WHEN status = 'awaiting_second_approver' THEN $2 ELSE second_approver_id END,
               approved_at = now()
           WHERE id = $3
           RETURNING id, order_id, return_type, reason_category, approved_refund_vnd, status`,
          [refundAmount, req.staff.id, ret.id]
        );

        if (refundAmount > 0) {
          await db.query(
            `INSERT INTO public.refund_payouts (
               return_id, order_id, branch_id, idempotency_key, payout_method,
               amount_vnd, provider_or_bank_ref, status
             ) VALUES ($1, $2, $3, $4, 'bank_transfer', $5, $6, 'pending')
             ON CONFLICT (idempotency_key) DO NOTHING`,
            [ret.id, ret.order_id, req.branchId, `payout:${ret.id}`, refundAmount, `REF-${ret.id}`]
          );
          await db.query(
            `UPDATE public.orders
             SET aftersales_status = 'approved_awaiting_payout',
                 updated_at = now()
             WHERE id = $1`,
            [ret.order_id]
          );
        }

        await audit(db, req.staff, 'return.approve', 'order_return', ret.id, note || 'Phê duyệt đổi trả',
          { status: ret.status }, approved, req.branchId);
        return approved;
      });
      res.json(updated);
    })
  );

  // 11. Execute Refund Payout (Accountant settles refund -> syncs order refunded_total_vnd to App)
  router.post(
    '/refunds/:id/execute',
    requireBranch(['owner', 'accountant']),
    handler(async (req, res) => {
      requireSingleBranch(req.branchId);
      const bankRef = String(req.body?.bankRef || `TXN-${Date.now()}`).trim();

      const updated = await withTransaction(pool, async (db) => {
        const { rows: [payout] } = await db.query(
          'SELECT * FROM public.refund_payouts WHERE id = $1 AND branch_id = $2 FOR UPDATE',
          [req.params.id, req.branchId]
        );
        if (!payout) throw new DomainError('REFUND_NOT_FOUND', 'Không tìm thấy phiếu hoàn tiền.', 404);
        if (payout.status === 'succeeded') return payout;

        const { rows: [after] } = await db.query(
          `UPDATE public.refund_payouts
           SET status = 'succeeded',
               provider_or_bank_ref = $1,
               executed_by = $2,
               executed_at = now()
           WHERE id = $3
           RETURNING id, order_id, payout_method, amount_vnd, status`,
          [bankRef, req.staff.id, payout.id]
        );

        if (payout.return_id) {
          await db.query(
            `UPDATE public.order_returns SET status = 'completed', completed_at = now() WHERE id = $1`,
            [payout.return_id]
          );
        }

        await db.query(
          `UPDATE public.orders
           SET refunded_total_vnd = LEAST(paid_total_vnd, refunded_total_vnd + $1),
               payment_status = CASE
                 WHEN paid_total_vnd > 0 AND refunded_total_vnd + $1 >= paid_total_vnd THEN 'refunded'
                 WHEN paid_total_vnd > 0 THEN 'partially_refunded'
                 ELSE payment_status
               END,
               aftersales_status = 'resolved',
               updated_at = now()
           WHERE id = $2`,
          [payout.amount_vnd, payout.order_id]
        );

        await audit(db, req.staff, 'refund.execute', 'refund_payout', payout.id, `Chi hoàn thành công (${bankRef})`,
          { status: payout.status }, after, req.branchId);
        return after;
      });
      res.json(updated);
    })
  );

  // 12. Product Review Moderation & Store Reply (Syncs immediately to App /products/:id/reviews)
  router.post(
    '/reviews/:id/moderate',
    requireBranch(['owner', 'branch_manager', 'cskh']),
    handler(async (req, res) => {
      requireSingleBranch(req.branchId);
      const status = String(req.body?.status || 'approved');
      const staffReply = String(req.body?.staffReply ?? '').trim();
      if (!['approved', 'hidden', 'pending'].includes(status)) {
        throw new DomainError('INVALID_STATUS', 'Trạng thái kiểm duyệt không hợp lệ.', 400);
      }

      const updated = await withTransaction(pool, async (db) => {
        const { rows: [rev] } = await db.query(
          `SELECT r.* FROM public.product_reviews r
           JOIN public.orders o ON o.id = r.order_id
           WHERE r.id = $1 AND o.branch_id = $2
           FOR UPDATE OF r`,
          [req.params.id, req.branchId]
        );
        if (!rev) throw new DomainError('REVIEW_NOT_FOUND', 'Không tìm thấy đánh giá.', 404);

        const { rows: [after] } = await db.query(
          `UPDATE public.product_reviews
           SET status = $1,
               staff_reply = CASE WHEN $2 <> '' THEN $2 ELSE staff_reply END,
               replied_by = CASE WHEN $2 <> '' THEN $3 ELSE replied_by END,
               replied_at = CASE WHEN $2 <> '' THEN now() ELSE replied_at END
           WHERE id = $4
           RETURNING id, product_id, rating, comment, status, staff_reply`,
          [status, staffReply, req.staff.id, rev.id]
        );

        await audit(db, req.staff, 'review.moderate', 'product_review', rev.id, staffReply || status,
          { status: rev.status }, after, req.branchId);
        return after;
      });
      res.json(updated);
    })
  );

  // 13. Promotion Upsert (Syncs immediately to App /catalog & /checkout/quote)
  router.post(
    '/promotions/upsert',
    requireBranch(['owner', 'branch_manager', 'content_editor']),
    handler(async (req, res) => {
      requireSingleBranch(req.branchId);
      const b = req.body ?? {};
      const rawCode = String(b.code || '').trim().toUpperCase();
      const title = String(b.title || '').trim();
      const description = String(b.description || '').trim().slice(0, 300);
      const promoType = String(b.promoType || 'percent');
      if (!/^[A-Z0-9_-]{3,24}$/.test(rawCode) || !title) {
        throw new DomainError('INVALID_PROMO', 'Nhập mã khuyến mại (3–24 ký tự in hoa/số) và tên chương trình.', 400);
      }
      if (!['percent', 'fixed', 'freeship'].includes(promoType)) {
        throw new DomainError('INVALID_PROMO_TYPE', 'Loại khuyến mại không hợp lệ.', 400);
      }

      const percentOff = promoType === 'percent' ? Math.min(100, Math.max(1, Math.round(Number(b.percentOff || 10)))) : 0;
      const fixedAmount = promoType === 'fixed' ? Math.max(1000, Math.round(Number(b.fixedAmountVnd || 20000))) : 0;
      const minSubtotal = Math.max(0, Math.round(Number(b.minSubtotalVnd || 0)));
      const maxDiscount = promoType === 'percent' ? Math.max(0, Math.round(Number(b.maxDiscountVnd || 0))) : 0;
      const rawMaxUses = b.maxTotalUses;
      const maxTotalUses =
        rawMaxUses === '' || rawMaxUses == null || Number(rawMaxUses) <= 0
          ? null
          : Math.round(Number(rawMaxUses));
      const startsAt = b.startsAt ? new Date(b.startsAt) : null;
      const expiresAt = b.expiresAt ? new Date(b.expiresAt) : null;
      if (startsAt && Number.isNaN(startsAt.getTime())) {
        throw new DomainError('INVALID_PROMO_DATES', 'Thời điểm bắt đầu không hợp lệ.', 400);
      }
      if (expiresAt && Number.isNaN(expiresAt.getTime())) {
        throw new DomainError('INVALID_PROMO_DATES', 'Thời điểm hết hạn không hợp lệ.', 400);
      }
      if (startsAt && expiresAt && expiresAt <= startsAt) {
        throw new DomainError('INVALID_PROMO_DATES', 'Thời điểm kết thúc phải sau thời điểm bắt đầu.', 400);
      }
      const active = b.active !== false;

      const saved = await withTransaction(pool, async (db) => {
        const { rows: [existing] } = await db.query(
          'SELECT code, used_count FROM public.promotions WHERE code = $1 FOR UPDATE',
          [rawCode]
        );
        if (existing && maxTotalUses !== null && existing.used_count > maxTotalUses) {
          throw new DomainError(
            'INVALID_MAX_USES',
            `Giới hạn lượt dùng (${maxTotalUses}) không được nhỏ hơn số lượt đã dùng (${existing.used_count}).`,
            409
          );
        }

        const { rows: [row] } = await db.query(
          `INSERT INTO public.promotions (
             code, title, description, promo_type, percent_off, fixed_amount_vnd,
             min_subtotal_vnd, max_discount_vnd, max_total_uses, starts_at, expires_at,
             applicable_branch_ids, active
           ) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, ARRAY[$12]::text[], $13)
           ON CONFLICT (code) DO UPDATE
           SET title = EXCLUDED.title,
               description = EXCLUDED.description,
               promo_type = EXCLUDED.promo_type,
               percent_off = EXCLUDED.percent_off,
               fixed_amount_vnd = EXCLUDED.fixed_amount_vnd,
               min_subtotal_vnd = EXCLUDED.min_subtotal_vnd,
               max_discount_vnd = EXCLUDED.max_discount_vnd,
               max_total_uses = EXCLUDED.max_total_uses,
               starts_at = EXCLUDED.starts_at,
               expires_at = EXCLUDED.expires_at,
               active = EXCLUDED.active,
               updated_at = now()
           RETURNING code, title, description, promo_type, percent_off, fixed_amount_vnd,
                     min_subtotal_vnd, max_discount_vnd, max_total_uses, used_count,
                     starts_at, expires_at, active`,
          [
            rawCode,
            title,
            description,
            promoType,
            percentOff,
            fixedAmount,
            minSubtotal,
            maxDiscount,
            maxTotalUses,
            startsAt ? startsAt.toISOString() : null,
            expiresAt ? expiresAt.toISOString() : null,
            req.branchId,
            active,
          ]
        );
        await audit(db, req.staff, 'promotion.upsert', 'promotion', rawCode, title, null, row, req.branchId);
        return row;
      });
      res.status(201).json(saved);
    })
  );

  // 14. CMS Mini App Publish (Syncs immediately to App /catalog.cms)
  router.post(
    '/cms/publish',
    requireBranch(['owner', 'branch_manager', 'content_editor']),
    handler(async (req, res) => {
      requireSingleBranch(req.branchId);
      const titleNote = String(req.body?.titleNote || '').trim();
      const announcement = String(req.body?.announcement || '').trim();
      const heroTitle = String(req.body?.heroTitle || '').trim();
      if (!titleNote) {
        throw new DomainError('INVALID_CMS', 'Nhập tiêu đề ghi chú phiên bản CMS.', 400);
      }

      const published = await withTransaction(pool, async (db) => {
        await db.query(
          `UPDATE public.cms_revisions
           SET status = 'archived'
           WHERE branch_id = $1 AND status = 'published'`,
          [req.branchId]
        );

        const contentJson = {
          announcement: announcement || titleNote,
          heroTitle: heroTitle || 'Thực phẩm tươi chuẩn Konni Mart mỗi ngày',
          updatedAt: new Date().toISOString(),
        };

        const { rows: [row] } = await db.query(
          `INSERT INTO public.cms_revisions (
             branch_id, status, title_note, content_json, created_by, published_by, published_at
           ) VALUES ($1, 'published', $2, $3::jsonb, $4, $4, now())
           RETURNING id, title_note, status, published_at`,
          [req.branchId, titleNote, JSON.stringify(contentJson), req.staff.id]
        );

        await audit(db, req.staff, 'cms.publish', 'cms_revision', String(row.id), titleNote, null, row, req.branchId);
        return row;
      });
      res.status(201).json(published);
    })
  );

  // 15. Full Catalog Workspace (Products + Categories, including hidden/paused items)
  router.get(
    '/catalog/workspace',
    requireBranch(['owner', 'branch_manager', 'picker', 'warehouse', 'cskh', 'accountant', 'content_editor']),
    handler(async (req, res) => {
      requireSingleBranch(req.branchId);
      const [branchRes, categoriesRes, productsRes] = await Promise.all([
        pool.query('SELECT id, name FROM public.branches WHERE id = $1', [req.branchId]),
        pool.query(
          `SELECT
             c.id, c.name, c.subtitle, c.image_url,
             c.fresh_claim_window_hours, c.sort_order, c.active,
             COUNT(p.id)::int AS product_count,
             COUNT(p.id) FILTER (WHERE p.active = true AND bp.is_selling = true)::int AS selling_count
           FROM public.categories c
           LEFT JOIN public.products p ON p.category_id = c.id
           LEFT JOIN public.branch_products bp ON bp.product_id = p.id AND bp.branch_id = $1
           GROUP BY c.id, c.name, c.subtitle, c.image_url, c.fresh_claim_window_hours, c.sort_order, c.active
           ORDER BY c.sort_order ASC, c.name ASC`,
          [req.branchId]
        ),
        pool.query(
          `SELECT
             p.id, p.sku_code, p.category_id, p.name, p.brand, p.origin, p.unit_label,
             p.sale_mode, p.price_per_kg_vnd, p.estimated_weight_grams,
             p.storage_mode, p.substitution_policy,
             p.base_price_vnd, p.compare_at_price_vnd,
             p.image_url, p.description, p.tags, p.active,
             COALESCE(bp.regular_price_vnd, p.base_price_vnd) AS regular_price_vnd,
             bp.promo_price_vnd,
             COALESCE(bp.promo_price_vnd, bp.regular_price_vnd, p.base_price_vnd) AS price_vnd,
             COALESCE(bp.on_hand_qty, 0) AS on_hand_qty,
             COALESCE(bp.reserved_qty, 0) AS reserved_qty,
             COALESCE(bp.quarantined_qty, 0) AS quarantined_qty,
             COALESCE(bp.online_available_qty, 0) AS stock,
             COALESCE(bp.reorder_point, 5) AS reorder_point,
             (p.active = true AND COALESCE(bp.is_selling, false) = true) AS is_selling
           FROM public.products p
           LEFT JOIN public.categories c ON c.id = p.category_id
           LEFT JOIN public.branch_products bp ON bp.product_id = p.id AND bp.branch_id = $1
           WHERE p.active = true OR $2::boolean
           ORDER BY c.sort_order ASC NULLS LAST, p.name ASC`,
          [req.branchId, req.query.include_archived === 'true']
        ),
      ]);
      if (!branchRes.rows[0]) {
        throw new DomainError('BRANCH_NOT_FOUND', 'Không tìm thấy chi nhánh đang chọn.', 404);
      }
      res.json({
        branch: branchRes.rows[0],
        categories: categoriesRes.rows,
        products: productsRes.rows,
      });
    })
  );

  // 16. Create / Update Product (Syncs immediately to Mini App /catalog, /products/suggest & /checkout/quote)
  router.post(
    '/catalog/products/upsert',
    requireBranch(['owner', 'branch_manager', 'content_editor', 'warehouse']),
    handler(async (req, res) => {
      requireSingleBranch(req.branchId);
      const body = req.body ?? {};
      const mode = body.mode === 'edit' ? 'edit' : 'create';
      const name = String(body.name || '').trim();
      const categoryId = String(body.categoryId || '').trim();
      const unitLabel = String(body.unitLabel || '').trim();
      const origin = String(body.origin || '').trim().slice(0, 80);
      const brand = String(body.brand || '').trim().slice(0, 80);
      const saleMode = body.saleMode === 'weight' ? 'weight' : 'unit';
      const storageMode = ['ambient', 'chilled', 'frozen'].includes(body.storageMode) ? body.storageMode : 'ambient';
      const substitutionPolicy = ['standard', 'explicit_customer_approval_only', 'no_substitution'].includes(body.substitutionPolicy)
        ? body.substitutionPolicy
        : 'standard';
      const description = String(body.description || '').trim().slice(0, 1200);
      const tags = normalizeProductTags(body.tags);
      const imageUrl = normalizeImageUrlInput(body.imageUrl);
      const isSelling = body.isSelling !== false;

      if (name.length < 2 || name.length > 160) {
        throw new DomainError('INVALID_PRODUCT_NAME', 'Tên sản phẩm phải từ 2 đến 160 ký tự.', 400);
      }
      if (!categoryId) {
        throw new DomainError('CATEGORY_REQUIRED', 'Vui lòng chọn ngành hàng cho sản phẩm.', 400);
      }
      if (unitLabel.length < 1 || unitLabel.length > 40) {
        throw new DomainError('INVALID_UNIT_LABEL', 'Nhập quy cách đóng gói / đơn vị tính (1–40 ký tự).', 400);
      }

      let pricePerKgVnd = null;
      let estimatedWeightGrams = null;
      let regularPriceVnd = Math.round(Number(body.regularPriceVnd ?? 0));

      if (saleMode === 'weight') {
        pricePerKgVnd = Math.round(Number(body.pricePerKgVnd || 0));
        estimatedWeightGrams = Math.round(Number(body.estimatedWeightGrams || 0));
        if (!Number.isSafeInteger(pricePerKgVnd) || pricePerKgVnd <= 0) {
          throw new DomainError('INVALID_WEIGHT_PRICE', 'Hàng cân ký cần đơn giá theo kg lớn hơn 0.', 400);
        }
        if (!Number.isSafeInteger(estimatedWeightGrams) || estimatedWeightGrams <= 0) {
          throw new DomainError('INVALID_WEIGHT_GRAMS', 'Hàng cân ký cần khối lượng dự kiến mỗi phần (gram) lớn hơn 0.', 400);
        }
        if (!Number.isSafeInteger(regularPriceVnd) || regularPriceVnd <= 0) {
          regularPriceVnd = Math.round((pricePerKgVnd * estimatedWeightGrams) / 1000);
        }
      } else if (!Number.isSafeInteger(regularPriceVnd) || regularPriceVnd < 0) {
        throw new DomainError('INVALID_PRICE', 'Giá bán sản phẩm không hợp lệ.', 400);
      }

      const rawCompare = Math.round(Number(body.compareAtPriceVnd || 0));
      const compareAtPriceVnd = rawCompare > regularPriceVnd ? rawCompare : regularPriceVnd;
      const reorderPoint = Math.min(9999, Math.max(0, Math.round(Number(body.reorderPoint ?? 5))));
      const rawSku = String(body.skuCode || '').trim().toUpperCase();
      if (rawSku && !/^[A-Z0-9_-]{2,48}$/.test(rawSku)) {
        throw new DomainError('INVALID_SKU', 'Mã SKU chỉ gồm chữ in hoa, số, dấu gạch ngang hoặc gạch dưới (2–48 ký tự).', 400);
      }

      const saved = await withTransaction(pool, async (db) => {
        const { rows: [cat] } = await db.query('SELECT id FROM public.categories WHERE id = $1', [categoryId]);
        if (!cat) {
          throw new DomainError('CATEGORY_NOT_FOUND', 'Ngành hàng đã chọn không tồn tại.', 404);
        }

        if (mode === 'create') {
          let productId = slugifyVi(body.id || name) || `sp-${Date.now()}`;
          const { rows: idClash } = await db.query('SELECT 1 FROM public.products WHERE id = $1', [productId]);
          if (idClash.length > 0) {
            productId = `${productId.slice(0, 42)}-${randomUUID().slice(0, 5)}`;
          }
          const skuCode = rawSku || `KM-${productId.toUpperCase().replace(/[^A-Z0-9]/g, '').slice(0, 14)}`;
          const { rows: skuClash } = await db.query('SELECT id FROM public.products WHERE sku_code = $1', [skuCode]);
          if (skuClash.length > 0) {
            throw new DomainError('DUPLICATE_SKU', `Mã SKU "${skuCode}" đã được dùng cho sản phẩm khác.`, 409);
          }

          const initialStock = Math.max(0, Math.trunc(Number(body.initialStock ?? 0)));
          if (!Number.isSafeInteger(initialStock) || initialStock < 0) {
            throw new DomainError('INVALID_INITIAL_STOCK', 'Tồn kho ban đầu phải là số nguyên từ 0 trở lên.', 400);
          }

          const { rows: [prod] } = await db.query(
            `INSERT INTO public.products (
               id, sku_code, category_id, name, brand, origin, unit_label,
               sale_mode, price_per_kg_vnd, estimated_weight_grams,
               storage_mode, substitution_policy, base_price_vnd, compare_at_price_vnd,
               image_url, description, tags, active
             ) VALUES (
               $1, $2, $3, $4, $5, $6, $7,
               $8, $9, $10,
               $11, $12, $13, $14,
               $15, $16, $17::text[], true
             ) RETURNING *`,
            [
              productId, skuCode, categoryId, name, brand, origin, unitLabel,
              saleMode, pricePerKgVnd, estimatedWeightGrams,
              storageMode, substitutionPolicy, regularPriceVnd, compareAtPriceVnd,
              imageUrl, description, tags,
            ]
          );

          const { rows: branchRows } = await db.query('SELECT id FROM public.branches');
          for (const b of branchRows) {
            const qty = b.id === req.branchId ? initialStock : 0;
            const sellingForBranch = b.id === req.branchId ? isSelling : false;
            await db.query(
              `INSERT INTO public.branch_products (
                 branch_id, product_id, regular_price_vnd, promo_price_vnd,
                 on_hand_qty, reorder_point, is_selling
               ) VALUES ($1, $2, $3, NULL, $4, $5, $6)
               ON CONFLICT (branch_id, product_id) DO NOTHING`,
              [b.id, productId, regularPriceVnd, qty, reorderPoint, sellingForBranch]
            );
          }

          if (initialStock > 0) {
            await db.query(
              `INSERT INTO public.stock_movements (
                 idempotency_key, branch_id, product_id, bucket, movement_type,
                 qty_delta, on_hand_after, reserved_after, quarantined_after, available_after,
                 reference_type, reference_id, reason, actor_staff_id, actor_label
               ) VALUES ($1, $2, $3, 'on_hand', 'receipt', $4, $4, 0, 0, $4, 'admin_create', $5, $6, $7, $8)`,
              [
                `init:${req.branchId}:${productId}:${randomUUID()}`,
                req.branchId,
                productId,
                initialStock,
                `NEW-${Date.now()}`,
                'Khởi tạo tồn kho khi tạo sản phẩm mới',
                req.staff.id,
                req.staff.email,
              ]
            );
          }

          await audit(
            db, req.staff, 'product.create', 'product', productId,
            `Thêm sản phẩm mới: ${name}`,
            null,
            { sku_code: skuCode, category_id: categoryId, regular_price_vnd: regularPriceVnd, initialStock, is_selling: isSelling },
            req.branchId
          );

          return { id: prod.id, sku_code: prod.sku_code, mode: 'create' };
        }

        // mode === 'edit'
        const productId = String(body.id || '').trim();
        if (!productId) {
          throw new DomainError('PRODUCT_ID_REQUIRED', 'Thiếu mã sản phẩm cần cập nhật.', 400);
        }
        const { rows: [beforeProd] } = await db.query(
          'SELECT * FROM public.products WHERE id = $1 FOR UPDATE',
          [productId]
        );
        if (!beforeProd) {
          throw new DomainError('PRODUCT_NOT_FOUND', 'Không tìm thấy sản phẩm trong danh mục.', 404);
        }

        const skuCode = rawSku || beforeProd.sku_code;
        const { rows: skuClash } = await db.query(
          'SELECT id FROM public.products WHERE sku_code = $1 AND id <> $2',
          [skuCode, productId]
        );
        if (skuClash.length > 0) {
          throw new DomainError('DUPLICATE_SKU', `Mã SKU "${skuCode}" đã thuộc về sản phẩm khác.`, 409);
        }

        const stockDelta = Number(body.stockDelta || 0);
        if (!Number.isInteger(stockDelta)) {
          throw new DomainError('INVALID_STOCK_DELTA', 'Biến động tồn kho phải là số nguyên.', 400);
        }

        await db.query(
          `UPDATE public.products
           SET sku_code = $2,
               category_id = $3,
               name = $4,
               brand = $5,
               origin = $6,
               unit_label = $7,
               sale_mode = $8,
               price_per_kg_vnd = $9,
               estimated_weight_grams = $10,
               storage_mode = $11,
               substitution_policy = $12,
               base_price_vnd = $13,
               compare_at_price_vnd = $14,
               price_version = price_version + 1,
               image_url = $15,
               description = $16,
               tags = $17::text[],
               active = true
           WHERE id = $1`,
          [
            productId, skuCode, categoryId, name, brand, origin, unitLabel,
            saleMode, pricePerKgVnd, estimatedWeightGrams,
            storageMode, substitutionPolicy, regularPriceVnd, compareAtPriceVnd,
            imageUrl, description, tags,
          ]
        );

        await db.query(
          `INSERT INTO public.branch_products (
             branch_id, product_id, regular_price_vnd, promo_price_vnd, on_hand_qty, reorder_point, is_selling
           ) VALUES ($1, $2, $3, NULL, 0, $4, $5)
           ON CONFLICT (branch_id, product_id) DO NOTHING`,
          [req.branchId, productId, regularPriceVnd, reorderPoint, isSelling]
        );

        const { rows: [beforeBp] } = await db.query(
          'SELECT * FROM public.branch_products WHERE branch_id = $1 AND product_id = $2 FOR UPDATE',
          [req.branchId, productId]
        );
        const nextOnHand = beforeBp.on_hand_qty + stockDelta;
        if (nextOnHand < beforeBp.reserved_qty + beforeBp.quarantined_qty) {
          throw new DomainError(
            'NEGATIVE_AVAILABLE_STOCK',
            'Tồn thực tế sau điều chỉnh không được nhỏ hơn lượng đang giữ cho đơn hàng.',
            409
          );
        }

        const { rows: [afterBp] } = await db.query(
          `UPDATE public.branch_products
           SET regular_price_vnd = $3,
               promo_price_vnd = NULL,
               on_hand_qty = $4,
               reorder_point = $5,
               is_selling = $6,
               price_version = price_version + 1,
               updated_at = now()
           WHERE branch_id = $1 AND product_id = $2
           RETURNING *`,
          [req.branchId, productId, regularPriceVnd, nextOnHand, reorderPoint, isSelling]
        );

        if (stockDelta !== 0) {
          await db.query(
            `INSERT INTO public.stock_movements (
               idempotency_key, branch_id, product_id, bucket, movement_type,
               qty_delta, on_hand_after, reserved_after, quarantined_after, available_after,
               reference_type, reference_id, reason, actor_staff_id, actor_label
             ) VALUES ($1, $2, $3, 'on_hand', $4, $5, $6, $7, $8, $9, 'admin_adjust', $10, $11, $12, $13)`,
            [
              `adj:${req.branchId}:${productId}:${randomUUID()}`,
              req.branchId,
              productId,
              stockDelta > 0 ? 'receipt' : 'adjustment',
              stockDelta,
              afterBp.on_hand_qty,
              afterBp.reserved_qty,
              afterBp.quarantined_qty,
              afterBp.available_qty,
              `ADJ-${Date.now()}`,
              String(body.reason || 'Cập nhật hồ sơ & tồn sản phẩm từ Admin'),
              req.staff.id,
              req.staff.email,
            ]
          );
        }

        await audit(
          db, req.staff, 'product.update', 'product', productId,
          `Cập nhật sản phẩm: ${name}`,
          {
            name: beforeProd.name,
            regular_price_vnd: beforeBp.regular_price_vnd,
            on_hand_qty: beforeBp.on_hand_qty,
            is_selling: beforeBp.is_selling,
          },
          {
            name,
            regular_price_vnd: afterBp.regular_price_vnd,
            on_hand_qty: afterBp.on_hand_qty,
            is_selling: afterBp.is_selling,
          },
          req.branchId
        );

        return { id: productId, sku_code: skuCode, mode: 'edit' };
      });

      res.status(mode === 'create' ? 201 : 200).json(saved);
    })
  );

  // 17. Quick 1-Click Selling Switch on Mini App
  router.post(
    '/catalog/products/toggle-selling',
    requireBranch(['owner', 'branch_manager', 'picker', 'warehouse', 'content_editor']),
    handler(async (req, res) => {
      requireSingleBranch(req.branchId);
      const productId = String(req.body?.productId || '').trim();
      const isSelling = Boolean(req.body?.isSelling);
      if (!productId) {
        throw new DomainError('PRODUCT_ID_REQUIRED', 'Thiếu mã sản phẩm.', 400);
      }

      const result = await withTransaction(pool, async (db) => {
        const { rows: [prod] } = await db.query(
          'SELECT id, name, base_price_vnd, active FROM public.products WHERE id = $1 FOR UPDATE',
          [productId]
        );
        if (!prod) {
          throw new DomainError('PRODUCT_NOT_FOUND', 'Không tìm thấy sản phẩm.', 404);
        }
        if (isSelling && !prod.active) {
          await db.query('UPDATE public.products SET active = true WHERE id = $1', [productId]);
        }

        await db.query(
          `INSERT INTO public.branch_products (branch_id, product_id, regular_price_vnd, is_selling)
           VALUES ($1, $2, $3, $4)
           ON CONFLICT (branch_id, product_id) DO UPDATE
           SET is_selling = EXCLUDED.is_selling,
               price_version = public.branch_products.price_version + 1,
               updated_at = now()`,
          [req.branchId, productId, prod.base_price_vnd, isSelling]
        );

        await audit(
          db,
          req.staff,
          'product.toggle_selling',
          'product',
          productId,
          isSelling ? 'Bật mở bán trên Mini App' : 'Tạm tắt mở bán trên Mini App',
          { is_selling: !isSelling },
          { is_selling: isSelling },
          req.branchId
        );
        return { productId, isSelling };
      });

      res.json(result);
    })
  );

  // 18. Create / Update Category for Mini App
  router.post(
    '/catalog/categories/upsert',
    requireBranch(['owner', 'branch_manager', 'content_editor', 'warehouse']),
    handler(async (req, res) => {
      requireSingleBranch(req.branchId);
      const body = req.body ?? {};
      const mode = body.mode === 'edit' ? 'edit' : 'create';
      const name = String(body.name || '').trim();
      const subtitle = String(body.subtitle || '').trim().slice(0, 120);
      const imageUrl = normalizeImageUrlInput(body.imageUrl);
      const freshHours = Math.min(720, Math.max(1, Math.round(Number(body.freshClaimWindowHours ?? 24))));
      const sortOrder = Math.min(9999, Math.max(0, Math.round(Number(body.sortOrder ?? 10))));
      const active = body.active !== false;

      if (name.length < 2 || name.length > 80) {
        throw new DomainError('INVALID_CATEGORY_NAME', 'Tên ngành hàng phải từ 2 đến 80 ký tự.', 400);
      }

      const saved = await withTransaction(pool, async (db) => {
        if (mode === 'create') {
          const categoryId = slugifyVi(body.id || name);
          if (!categoryId) {
            throw new DomainError('INVALID_CATEGORY_ID', 'Mã ngành hàng phải chứa ít nhất 1 chữ cái hoặc số.', 400);
          }
          const { rows: clash } = await db.query('SELECT 1 FROM public.categories WHERE id = $1', [categoryId]);
          if (clash.length > 0) {
            throw new DomainError('DUPLICATE_CATEGORY', `Mã ngành hàng "${categoryId}" đã tồn tại.`, 409);
          }

          const { rows: [row] } = await db.query(
            `INSERT INTO public.categories (
               id, name, subtitle, image_url, fresh_claim_window_hours, sort_order, active
             ) VALUES ($1, $2, $3, $4, $5, $6, $7)
             RETURNING *`,
            [categoryId, name, subtitle, imageUrl, freshHours, sortOrder, active]
          );

          await audit(db, req.staff, 'category.create', 'category', categoryId, `Thêm ngành hàng: ${name}`, null, row, req.branchId);
          return row;
        }

        const categoryId = String(body.id || '').trim();
        if (!categoryId) {
          throw new DomainError('CATEGORY_ID_REQUIRED', 'Thiếu mã ngành hàng cần cập nhật.', 400);
        }
        const { rows: [before] } = await db.query('SELECT * FROM public.categories WHERE id = $1 FOR UPDATE', [categoryId]);
        if (!before) {
          throw new DomainError('CATEGORY_NOT_FOUND', 'Không tìm thấy ngành hàng.', 404);
        }

        const { rows: [row] } = await db.query(
          `UPDATE public.categories
           SET name = $2,
               subtitle = $3,
               image_url = $4,
               fresh_claim_window_hours = $5,
               sort_order = $6,
               active = $7,
               updated_at = now()
           WHERE id = $1
           RETURNING *`,
          [categoryId, name, subtitle, imageUrl, freshHours, sortOrder, active]
        );

        await audit(db, req.staff, 'category.update', 'category', categoryId, `Cập nhật ngành hàng: ${name}`, before, row, req.branchId);
        return row;
      });

      res.status(mode === 'create' ? 201 : 200).json(saved);
    })
  );

  // 19. Toggle Category Visibility on Mini App
  router.post(
    '/catalog/categories/toggle',
    requireBranch(['owner', 'branch_manager', 'content_editor']),
    handler(async (req, res) => {
      requireSingleBranch(req.branchId);
      const categoryId = String(req.body?.categoryId || '').trim();
      const active = Boolean(req.body?.active);
      if (!categoryId) {
        throw new DomainError('CATEGORY_ID_REQUIRED', 'Thiếu mã ngành hàng.', 400);
      }

      const updated = await withTransaction(pool, async (db) => {
        const { rows: [before] } = await db.query('SELECT id, active FROM public.categories WHERE id = $1 FOR UPDATE', [categoryId]);
        if (!before) {
          throw new DomainError('CATEGORY_NOT_FOUND', 'Không tìm thấy ngành hàng.', 404);
        }
        await db.query('UPDATE public.categories SET active = $2, updated_at = now() WHERE id = $1', [categoryId, active]);
        await audit(
          db,
          req.staff,
          'category.toggle',
          'category',
          categoryId,
          active ? 'Hiện ngành hàng trên Mini App' : 'Ẩn ngành hàng trên Mini App',
          { active: before.active },
          { active },
          req.branchId
        );
        return { categoryId, active };
      });

      res.json(updated);
    })
  );

  // 20. Operations Workspace (Branch Intake Status, Thresholds, Delivery Zones, Slot Templates)
  router.get(
    '/operations/workspace',
    requireBranch(['owner', 'branch_manager', 'warehouse', 'shipper', 'cskh']),
    handler(async (req, res) => {
      requireSingleBranch(req.branchId);
      const [branchRes, threshRes, zonesRes, slotsRes] = await Promise.all([
        pool.query(
          `SELECT id, code, name, address, support_phone, accepting_new_orders, pause_reason, manager_approval_limit_vnd
           FROM public.branches WHERE id = $1`,
          [req.branchId]
        ),
        pool.query('SELECT * FROM public.branch_operational_configs WHERE branch_id = $1', [req.branchId]),
        pool.query(
          `SELECT id, code, name, district_name, ward_keywords, base_fee_vnd,
                  free_ship_threshold_vnd, min_order_vnd, sort_order, active
           FROM public.delivery_zones
           WHERE branch_id = $1
           ORDER BY sort_order ASC, name ASC`,
          [req.branchId]
        ),
        pool.query(
          `SELECT id, label, start_time, end_time, cutoff_minutes, default_capacity,
                  surcharge_vnd, sort_order, active
           FROM public.delivery_slot_templates
           WHERE branch_id = $1
           ORDER BY sort_order ASC, start_time ASC`,
          [req.branchId]
        ),
      ]);
      if (!branchRes.rows[0]) {
        throw new DomainError('BRANCH_NOT_FOUND', 'Không tìm thấy chi nhánh.', 404);
      }
      res.json({
        branch: branchRes.rows[0],
        thresholds: threshRes.rows[0] || null,
        zones: zonesRes.rows,
        slots: slotsRes.rows,
      });
    })
  );

  // 21. Emergency Pause / Resume Online Orders
  router.post(
    '/operations/branch/order-intake',
    requireBranch(['owner', 'branch_manager']),
    handler(async (req, res) => {
      requireSingleBranch(req.branchId);
      const acceptingNewOrders = Boolean(req.body?.acceptingNewOrders);
      const pauseReason = acceptingNewOrders
        ? ''
        : String(req.body?.pauseReason || '').trim().slice(0, 200);
      if (!acceptingNewOrders && pauseReason.length < 3) {
        throw new DomainError('PAUSE_REASON_REQUIRED', 'Nhập lý do tạm ngưng nhận đơn để hiển thị cho khách.', 400);
      }

      const updated = await withTransaction(pool, async (db) => {
        const { rows: [before] } = await db.query(
          'SELECT id, accepting_new_orders, pause_reason FROM public.branches WHERE id = $1 FOR UPDATE',
          [req.branchId]
        );
        if (!before) throw new DomainError('BRANCH_NOT_FOUND', 'Không tìm thấy chi nhánh.', 404);

        const { rows: [after] } = await db.query(
          `UPDATE public.branches
           SET accepting_new_orders = $2,
               pause_reason = $3,
               updated_at = now()
           WHERE id = $1
           RETURNING id, code, name, address, support_phone, accepting_new_orders, pause_reason, manager_approval_limit_vnd`,
          [req.branchId, acceptingNewOrders, pauseReason]
        );

        await audit(
          db,
          req.staff,
          acceptingNewOrders ? 'branch.resume_orders' : 'branch.pause_orders',
          'branch',
          req.branchId,
          acceptingNewOrders ? 'Mở nhận đơn Online trở lại' : pauseReason,
          { accepting_new_orders: before.accepting_new_orders, pause_reason: before.pause_reason },
          { accepting_new_orders: after.accepting_new_orders, pause_reason: after.pause_reason },
          req.branchId
        );
        return after;
      });
      res.json({ branch: updated });
    })
  );

  // 22. Update Branch Profile & SLA Thresholds
  router.post(
    '/operations/thresholds/update',
    requireBranch(['owner', 'branch_manager']),
    handler(async (req, res) => {
      requireSingleBranch(req.branchId);
      const b = req.body ?? {};
      const branchName = String(b.branchName || '').trim();
      const supportPhone = String(b.supportPhone || '').trim();
      const branchAddress = String(b.branchAddress || '').trim();
      const confirmSla = Math.round(Number(b.confirmSlaMinutes ?? 10));
      const subWait = Math.round(Number(b.substitutionWaitMinutes ?? 10));
      const holdMins = Math.round(Number(b.onlinePaymentHoldMinutes ?? 15));
      const underweightPct = Number(b.defaultUnderweightPct ?? 5);
      const overageCapVnd = Math.round(Number(b.maxOrderOverageCapVnd ?? 10000));
      const preservePromo = b.preservePromoOnStoreShortage !== false;
      const nearExpiryDays = Math.round(Number(b.nearExpiryWarnDays ?? 3));

      if (branchName.length < 2 || branchName.length > 100) {
        throw new DomainError('INVALID_BRANCH_NAME', 'Tên hiển thị chi nhánh phải từ 2 đến 100 ký tự.', 400);
      }
      if (supportPhone.length < 6 || supportPhone.length > 30) {
        throw new DomainError('INVALID_PHONE', 'Số hotline CSKH phải từ 6 đến 30 ký tự.', 400);
      }
      if (branchAddress.length < 5 || branchAddress.length > 250) {
        throw new DomainError('INVALID_ADDRESS', 'Địa chỉ cửa hàng phải từ 5 đến 250 ký tự.', 400);
      }
      if (!Number.isSafeInteger(confirmSla) || confirmSla < 1 || confirmSla > 180) {
        throw new DomainError('INVALID_SLA', 'SLA xác nhận đơn COD phải từ 1 đến 180 phút.', 400);
      }
      if (!Number.isSafeInteger(subWait) || subWait < 2 || subWait > 120) {
        throw new DomainError('INVALID_SUB_WAIT', 'Thời gian chờ khách duyệt thay món phải từ 2 đến 120 phút.', 400);
      }
      if (!Number.isSafeInteger(holdMins) || holdMins < 3 || holdMins > 120) {
        throw new DomainError('INVALID_HOLD_MINS', 'Thời gian giữ chỗ thanh toán Online phải từ 3 đến 120 phút.', 400);
      }
      if (!Number.isFinite(underweightPct) || underweightPct < 0 || underweightPct > 30) {
        throw new DomainError('INVALID_UNDERWEIGHT_PCT', 'Dung sai nhẹ cân tự động phải từ 0% đến 30%.', 400);
      }
      if (!Number.isSafeInteger(overageCapVnd) || overageCapVnd < 0) {
        throw new DomainError('INVALID_OVERAGE_CAP', 'Trần phụ thu cân nặng không được âm.', 400);
      }
      if (!Number.isSafeInteger(nearExpiryDays) || nearExpiryDays < 1 || nearExpiryDays > 90) {
        throw new DomainError('INVALID_EXPIRY_DAYS', 'Cảnh báo lô cận hạn phải từ 1 đến 90 ngày.', 400);
      }

      const result = await withTransaction(pool, async (db) => {
        const { rows: [branchAfter] } = await db.query(
          `UPDATE public.branches
           SET name = $2, support_phone = $3, address = $4, updated_at = now()
           WHERE id = $1
           RETURNING id, code, name, address, support_phone, accepting_new_orders, pause_reason, manager_approval_limit_vnd`,
          [req.branchId, branchName, supportPhone, branchAddress]
        );
        if (!branchAfter) throw new DomainError('BRANCH_NOT_FOUND', 'Không tìm thấy chi nhánh.', 404);

        const { rows: [threshAfter] } = await db.query(
          `INSERT INTO public.branch_operational_configs (
             branch_id, confirm_sla_minutes, substitution_wait_minutes, online_payment_hold_minutes,
             default_underweight_pct, max_order_overage_cap_vnd, preserve_promo_on_store_shortage,
             near_expiry_warn_days, config_version, updated_by_label
           ) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, 1, $9)
           ON CONFLICT (branch_id) DO UPDATE SET
             confirm_sla_minutes = EXCLUDED.confirm_sla_minutes,
             substitution_wait_minutes = EXCLUDED.substitution_wait_minutes,
             online_payment_hold_minutes = EXCLUDED.online_payment_hold_minutes,
             default_underweight_pct = EXCLUDED.default_underweight_pct,
             max_order_overage_cap_vnd = EXCLUDED.max_order_overage_cap_vnd,
             preserve_promo_on_store_shortage = EXCLUDED.preserve_promo_on_store_shortage,
             near_expiry_warn_days = EXCLUDED.near_expiry_warn_days,
             config_version = public.branch_operational_configs.config_version + 1,
             updated_by_label = EXCLUDED.updated_by_label,
             updated_at = now()
           RETURNING *`,
          [
            req.branchId,
            confirmSla,
            subWait,
            holdMins,
            underweightPct,
            overageCapVnd,
            preservePromo,
            nearExpiryDays,
            req.staff.email,
          ]
        );

        await audit(
          db,
          req.staff,
          'branch.update_thresholds',
          'branch',
          req.branchId,
          'Cập nhật thông tin cửa hàng & ngưỡng SLA',
          null,
          { branchName, supportPhone, confirmSla, underweightPct, overageCapVnd },
          req.branchId
        );
        return { branch: branchAfter, thresholds: threshAfter };
      });
      res.json(result);
    })
  );

  // 23. Create / Edit Delivery Zone
  router.post(
    '/operations/zones/upsert',
    requireBranch(['owner', 'branch_manager']),
    handler(async (req, res) => {
      requireSingleBranch(req.branchId);
      const b = req.body ?? {};
      const mode = b.mode === 'edit' ? 'edit' : 'create';
      const name = String(b.name || '').trim();
      const districtName = String(b.districtName || '').trim();
      const rawKeywords = Array.isArray(b.wardKeywords)
        ? b.wardKeywords
        : String(b.wardKeywords || '').split(',');
      const wardKeywords = rawKeywords
        .map((k) => String(k || '').trim())
        .filter(Boolean)
        .slice(0, 20);
      const baseFeeVnd = Math.round(Number(b.baseFeeVnd ?? 20000));
      const freeShipThresholdVnd = Math.round(Number(b.freeShipThresholdVnd ?? 300000));
      const minOrderVnd = Math.round(Number(b.minOrderVnd ?? 0));
      const sortOrder = Math.min(9999, Math.max(0, Math.round(Number(b.sortOrder ?? 10))));
      const active = b.active !== false;

      if (name.length < 2 || name.length > 100) {
        throw new DomainError('INVALID_ZONE_NAME', 'Tên vùng giao phải từ 2 đến 100 ký tự.', 400);
      }
      if (districtName.length < 2 || districtName.length > 80) {
        throw new DomainError('INVALID_DISTRICT', 'Nhập tên Quận / Huyện phục vụ.', 400);
      }
      if (!Number.isSafeInteger(baseFeeVnd) || baseFeeVnd < 0) {
        throw new DomainError('INVALID_FEE', 'Phí giao hàng không được âm.', 400);
      }
      if (!Number.isSafeInteger(freeShipThresholdVnd) || freeShipThresholdVnd < 0) {
        throw new DomainError('INVALID_FREESHIP', 'Ngưỡng Freeship không được âm.', 400);
      }
      if (!Number.isSafeInteger(minOrderVnd) || minOrderVnd < 0) {
        throw new DomainError('INVALID_MIN_ORDER', 'Giá trị đơn tối thiểu không được âm.', 400);
      }

      const saved = await withTransaction(pool, async (db) => {
        if (mode === 'create') {
          const code =
            String(b.code || '').trim().toUpperCase() ||
            `ZONE-${slugifyVi(name).toUpperCase().replace(/[^A-Z0-9]/g, '').slice(0, 14)}-${randomUUID().slice(0, 4).toUpperCase()}`;
          const { rows: clash } = await db.query('SELECT 1 FROM public.delivery_zones WHERE code = $1', [code]);
          if (clash.length > 0) {
            throw new DomainError('DUPLICATE_ZONE_CODE', `Mã vùng giao "${code}" đã tồn tại.`, 409);
          }
          const { rows: [row] } = await db.query(
            `INSERT INTO public.delivery_zones (
               code, name, branch_id, district_name, ward_keywords,
               base_fee_vnd, free_ship_threshold_vnd, min_order_vnd, sort_order, active
             ) VALUES ($1, $2, $3, $4, $5::text[], $6, $7, $8, $9, $10)
             RETURNING id, code, name, district_name, ward_keywords, base_fee_vnd, free_ship_threshold_vnd, min_order_vnd, sort_order, active`,
            [code, name, req.branchId, districtName, wardKeywords, baseFeeVnd, freeShipThresholdVnd, minOrderVnd, sortOrder, active]
          );
          await audit(db, req.staff, 'delivery_zone.create', 'delivery_zone', row.id, name, null, row, req.branchId);
          return row;
        }

        const zoneId = String(b.id || '').trim();
        if (!zoneId) throw new DomainError('ZONE_ID_REQUIRED', 'Thiếu mã vùng giao cần cập nhật.', 400);
        const { rows: [before] } = await db.query(
          'SELECT * FROM public.delivery_zones WHERE id = $1 AND branch_id = $2 FOR UPDATE',
          [zoneId, req.branchId]
        );
        if (!before) throw new DomainError('ZONE_NOT_FOUND', 'Không tìm thấy vùng giao.', 404);

        const { rows: [row] } = await db.query(
          `UPDATE public.delivery_zones
           SET name = $3,
               district_name = $4,
               ward_keywords = $5::text[],
               base_fee_vnd = $6,
               free_ship_threshold_vnd = $7,
               min_order_vnd = $8,
               sort_order = $9,
               active = $10,
               updated_at = now()
           WHERE id = $1 AND branch_id = $2
           RETURNING id, code, name, district_name, ward_keywords, base_fee_vnd, free_ship_threshold_vnd, min_order_vnd, sort_order, active`,
          [zoneId, req.branchId, name, districtName, wardKeywords, baseFeeVnd, freeShipThresholdVnd, minOrderVnd, sortOrder, active]
        );
        await audit(db, req.staff, 'delivery_zone.update', 'delivery_zone', row.id, name, before, row, req.branchId);
        return row;
      });
      res.status(mode === 'create' ? 201 : 200).json(saved);
    })
  );

  // 24. Toggle Delivery Zone Active
  router.post(
    '/operations/zones/toggle',
    requireBranch(['owner', 'branch_manager']),
    handler(async (req, res) => {
      requireSingleBranch(req.branchId);
      const zoneId = String(req.body?.zoneId || '').trim();
      const active = Boolean(req.body?.active);
      if (!zoneId) throw new DomainError('ZONE_ID_REQUIRED', 'Thiếu mã vùng giao.', 400);

      const result = await withTransaction(pool, async (db) => {
        const { rows: [before] } = await db.query(
          'SELECT id, active FROM public.delivery_zones WHERE id = $1 AND branch_id = $2 FOR UPDATE',
          [zoneId, req.branchId]
        );
        if (!before) throw new DomainError('ZONE_NOT_FOUND', 'Không tìm thấy vùng giao.', 404);
        await db.query(
          'UPDATE public.delivery_zones SET active = $3, updated_at = now() WHERE id = $1 AND branch_id = $2',
          [zoneId, req.branchId, active]
        );
        await audit(
          db,
          req.staff,
          'delivery_zone.toggle',
          'delivery_zone',
          zoneId,
          active ? 'Mở lại vùng giao' : 'Tạm ngưng vùng giao',
          { active: before.active },
          { active },
          req.branchId
        );
        return { zoneId, active };
      });
      res.json(result);
    })
  );

  // 25. Create / Edit Delivery Slot Template
  router.post(
    '/operations/slots/upsert',
    requireBranch(['owner', 'branch_manager']),
    handler(async (req, res) => {
      requireSingleBranch(req.branchId);
      const b = req.body ?? {};
      const mode = b.mode === 'edit' ? 'edit' : 'create';
      const label = String(b.label || '').trim();
      const startTime = String(b.startTime || '').trim().slice(0, 5);
      const endTime = String(b.endTime || '').trim().slice(0, 5);
      const cutoffMinutes = Math.min(720, Math.max(0, Math.round(Number(b.cutoffMinutes ?? 30))));
      const defaultCapacity = Math.min(9999, Math.max(0, Math.round(Number(b.defaultCapacity ?? 20))));
      const surchargeVnd = Math.max(0, Math.round(Number(b.surchargeVnd ?? 0)));
      const sortOrder = Math.min(9999, Math.max(0, Math.round(Number(b.sortOrder ?? 10))));
      const active = b.active !== false;

      if (label.length < 2 || label.length > 80) {
        throw new DomainError('INVALID_SLOT_LABEL', 'Tên khung giờ hiển thị phải từ 2 đến 80 ký tự.', 400);
      }
      if (!/^\d{2}:\d{2}$/.test(startTime) || !/^\d{2}:\d{2}$/.test(endTime) || endTime <= startTime) {
        throw new DomainError('INVALID_SLOT_TIME', 'Giờ kết thúc phải lớn hơn giờ bắt đầu (định dạng HH:MM).', 400);
      }

      const saved = await withTransaction(pool, async (db) => {
        if (mode === 'create') {
          let slotId = slugifyVi(b.id || `${req.branchId}-${startTime}-${endTime}`);
          const { rows: clash } = await db.query('SELECT 1 FROM public.delivery_slot_templates WHERE id = $1', [slotId]);
          if (clash.length > 0) {
            slotId = `${slotId.slice(0, 42)}-${randomUUID().slice(0, 4)}`;
          }
          const { rows: [row] } = await db.query(
            `INSERT INTO public.delivery_slot_templates (
               id, branch_id, label, start_time, end_time,
               cutoff_minutes, default_capacity, surcharge_vnd, sort_order, active
             ) VALUES ($1, $2, $3, $4::time, $5::time, $6, $7, $8, $9, $10)
             RETURNING id, label, start_time, end_time, cutoff_minutes, default_capacity, surcharge_vnd, sort_order, active`,
            [slotId, req.branchId, label, startTime, endTime, cutoffMinutes, defaultCapacity, surchargeVnd, sortOrder, active]
          );
          await audit(db, req.staff, 'delivery_slot.create', 'delivery_slot', row.id, label, null, row, req.branchId);
          return row;
        }

        const slotId = String(b.id || '').trim();
        if (!slotId) throw new DomainError('SLOT_ID_REQUIRED', 'Thiếu mã khung giờ.', 400);
        const { rows: [before] } = await db.query(
          'SELECT * FROM public.delivery_slot_templates WHERE id = $1 AND branch_id = $2 FOR UPDATE',
          [slotId, req.branchId]
        );
        if (!before) throw new DomainError('SLOT_NOT_FOUND', 'Không tìm thấy khung giờ.', 404);

        const { rows: [row] } = await db.query(
          `UPDATE public.delivery_slot_templates
           SET label = $3,
               start_time = $4::time,
               end_time = $5::time,
               cutoff_minutes = $6,
               default_capacity = $7,
               surcharge_vnd = $8,
               sort_order = $9,
               active = $10
           WHERE id = $1 AND branch_id = $2
           RETURNING id, label, start_time, end_time, cutoff_minutes, default_capacity, surcharge_vnd, sort_order, active`,
          [slotId, req.branchId, label, startTime, endTime, cutoffMinutes, defaultCapacity, surchargeVnd, sortOrder, active]
        );
        await audit(db, req.staff, 'delivery_slot.update', 'delivery_slot', row.id, label, before, row, req.branchId);
        return row;
      });
      res.status(mode === 'create' ? 201 : 200).json(saved);
    })
  );

  // 26. Toggle Delivery Slot Active
  router.post(
    '/operations/slots/toggle',
    requireBranch(['owner', 'branch_manager']),
    handler(async (req, res) => {
      requireSingleBranch(req.branchId);
      const slotId = String(req.body?.slotId || '').trim();
      const active = Boolean(req.body?.active);
      if (!slotId) throw new DomainError('SLOT_ID_REQUIRED', 'Thiếu mã khung giờ.', 400);

      const result = await withTransaction(pool, async (db) => {
        const { rows: [before] } = await db.query(
          'SELECT id, active FROM public.delivery_slot_templates WHERE id = $1 AND branch_id = $2 FOR UPDATE',
          [slotId, req.branchId]
        );
        if (!before) throw new DomainError('SLOT_NOT_FOUND', 'Không tìm thấy khung giờ.', 404);
        await db.query(
          'UPDATE public.delivery_slot_templates SET active = $3 WHERE id = $1 AND branch_id = $2',
          [slotId, req.branchId, active]
        );
        await audit(
          db,
          req.staff,
          'delivery_slot.toggle',
          'delivery_slot',
          slotId,
          active ? 'Mở khung giờ giao' : 'Tạm đóng khung giờ giao',
          { active: before.active },
          { active },
          req.branchId
        );
        return { slotId, active };
      });
      res.json(result);
    })
  );

  // 27. Mini App CMS & Policy Workspace
  router.get(
    '/miniapp/workspace',
    requireBranch(['owner', 'branch_manager', 'content_editor', 'cskh']),
    handler(async (req, res) => {
      requireSingleBranch(req.branchId);
      const [publishedRes, revisionsRes, policiesRes, categoriesRes, productsRes] = await Promise.all([
        pool.query(
          `SELECT id, branch_id, status, title_note, content_json, published_at, created_at
           FROM public.cms_revisions
           WHERE status = 'published' AND (branch_id = $1 OR branch_id IS NULL)
           ORDER BY (branch_id IS NOT NULL) DESC, id DESC
           LIMIT 1`,
          [req.branchId]
        ),
        pool.query(
          `SELECT id, branch_id, status, title_note, content_json, published_at, created_at
           FROM public.cms_revisions
           WHERE branch_id = $1 OR branch_id IS NULL
           ORDER BY id DESC
           LIMIT 15`,
          [req.branchId]
        ),
        pool.query(
          `SELECT id, policy_type, version_number, status, title, content_markdown, effective_from, created_at
           FROM public.policy_versions
           ORDER BY policy_type ASC, version_number DESC`
        ),
        pool.query('SELECT id, name FROM public.categories WHERE active = true ORDER BY sort_order ASC, name ASC'),
        pool.query(
          `SELECT p.id, p.name, p.sku_code, p.image_url,
                  COALESCE(bp.promo_price_vnd, bp.regular_price_vnd, p.base_price_vnd) AS price_vnd
           FROM public.products p
           JOIN public.branch_products bp ON bp.product_id = p.id AND bp.branch_id = $1
           WHERE p.active = true AND bp.is_selling = true
           ORDER BY p.name ASC`,
          [req.branchId]
        ),
      ]);
      res.json({
        publishedCms: publishedRes.rows[0] || null,
        revisions: revisionsRes.rows,
        policies: policiesRes.rows,
        categories: categoriesRes.rows,
        products: productsRes.rows,
      });
    })
  );

  // 28. Full Mini App Storefront CMS Publish (100% compatible with storefront-content.ts Zod schema)
  router.post(
    '/miniapp/cms/publish',
    requireBranch(['owner', 'branch_manager', 'content_editor']),
    handler(async (req, res) => {
      requireSingleBranch(req.branchId);
      const titleNote = String(req.body?.titleNote || 'Cập nhật giao diện Mini App').trim().slice(0, 120);
      const raw = req.body?.content ?? {};

      const rawBanners = Array.isArray(raw.banners) ? raw.banners.slice(0, 6) : [];
      if (rawBanners.length === 0) {
        throw new DomainError('BANNER_REQUIRED', 'Cần ít nhất 1 banner chính cho trang chủ Mini App.', 400);
      }

      const banners = rawBanners.map((b, idx) => {
        const title = String(b?.title || '').trim();
        const image = String(b?.image || '').trim();
        const target = String(b?.target || 'all').trim() || 'all';
        const id = String(b?.id || (idx === 0 ? 'hero-main' : `banner-${idx + 1}`)).trim();
        if (!title) {
          throw new DomainError('INVALID_BANNER_TITLE', `Nhập tiêu đề cho Banner #${idx + 1}.`, 400);
        }
        try {
          const parsed = new URL(image);
          if (parsed.protocol !== 'https:') throw new Error('protocol');
        } catch {
          throw new DomainError(
            'INVALID_BANNER_IMAGE',
            `Ảnh Banner "${title}" trên Zalo Mini App bắt buộc dùng đường dẫn hợp lệ bắt đầu bằng https://`,
            400
          );
        }
        return { id, title, image, target, active: b?.active !== false };
      });

      const canonicalBlockIds = ['hero', 'benefits', 'categories', 'sale', 'featured'];
      const incomingBlocks = Array.isArray(raw.blocks) ? raw.blocks : [];
      const blocks = canonicalBlockIds.map((id, order) => {
        const match = incomingBlocks.find((item) => item?.id === id);
        return {
          id,
          visible: match ? match.visible !== false : true,
          order,
        };
      });

      const featuredProductIds = Array.isArray(raw.featuredProductIds)
        ? [...new Set(raw.featuredProductIds.map((id) => String(id || '').trim()).filter(Boolean))].slice(0, 12)
        : [];

      const contentJson = {
        storeName: String(raw.storeName || 'KONNI MART').trim() || 'KONNI MART',
        announcement: String(raw.announcement || '').trim(),
        heroEyebrow: String(raw.heroEyebrow || 'Hàng nội địa Nhật · Mẹ & Bé').trim(),
        heroTitle: String(raw.heroTitle || 'Hàng Nhật cho mẹ, bé và gia đình').trim(),
        heroSubtitle: String(raw.heroSubtitle || '').trim(),
        banners,
        blocks,
        featuredProductIds,
        deliveryPolicyNote: String(raw.deliveryPolicyNote || '').trim(),
        privacyPolicyNote: String(raw.privacyPolicyNote || '').trim(),
        updatedAt: new Date().toISOString(),
      };

      const published = await withTransaction(pool, async (db) => {
        await db.query(
          `UPDATE public.cms_revisions
           SET status = 'archived'
           WHERE branch_id = $1 AND status = 'published'`,
          [req.branchId]
        );
        const { rows: [row] } = await db.query(
          `INSERT INTO public.cms_revisions (
             branch_id, status, title_note, content_json, created_by, published_by, published_at
           ) VALUES ($1, 'published', $2, $3::jsonb, $4, $4, now())
           RETURNING id, branch_id, status, title_note, content_json, published_at`,
          [req.branchId, titleNote, JSON.stringify(contentJson), req.staff.id]
        );
        await audit(db, req.staff, 'cms.publish', 'cms_revision', String(row.id), titleNote, null, { id: row.id }, req.branchId);
        return row;
      });

      res.status(201).json(published);
    })
  );

  // 29. Rollback Mini App CMS to Previous Revision
  router.post(
    '/miniapp/cms/rollback',
    requireBranch(['owner', 'branch_manager', 'content_editor']),
    handler(async (req, res) => {
      requireSingleBranch(req.branchId);
      const revisionId = Number(req.body?.revisionId);
      if (!Number.isSafeInteger(revisionId) || revisionId <= 0) {
        throw new DomainError('INVALID_REVISION_ID', 'Mã phiên bản khôi phục không hợp lệ.', 400);
      }

      const restored = await withTransaction(pool, async (db) => {
        const { rows: [target] } = await db.query(
          `SELECT id, title_note, content_json
           FROM public.cms_revisions
           WHERE id = $1 AND (branch_id = $2 OR branch_id IS NULL)`,
          [revisionId, req.branchId]
        );
        if (!target) {
          throw new DomainError('REVISION_NOT_FOUND', 'Không tìm thấy phiên bản CMS cần khôi phục.', 404);
        }

        await db.query(
          `UPDATE public.cms_revisions
           SET status = 'archived'
           WHERE branch_id = $1 AND status = 'published'`,
          [req.branchId]
        );

        const titleNote = `Khôi phục từ #${target.id}: ${target.title_note || 'Bản trước'}`.slice(0, 120);
        const { rows: [row] } = await db.query(
          `INSERT INTO public.cms_revisions (
             branch_id, status, title_note, content_json, rolled_back_from_id, created_by, published_by, published_at
           ) VALUES ($1, 'published', $2, $3::jsonb, $4, $5, $5, now())
           RETURNING id, branch_id, status, title_note, content_json, published_at`,
          [req.branchId, titleNote, JSON.stringify(target.content_json), target.id, req.staff.id]
        );
        await audit(db, req.staff, 'cms.rollback', 'cms_revision', String(row.id), titleNote, null, { restoredFrom: target.id }, req.branchId);
        return row;
      });

      res.status(201).json(restored);
    })
  );

  // 30. Publish New Version of Storefront Policy (syncs to GET /api/v1/policies)
  router.post(
    '/miniapp/policies/publish',
    requireBranch(['owner', 'branch_manager', 'content_editor']),
    handler(async (req, res) => {
      requireSingleBranch(req.branchId);
      const policyType = String(req.body?.policyType || '').trim();
      const title = String(req.body?.title || '').trim();
      const contentMarkdown = String(req.body?.contentMarkdown || '').trim();

      if (!['delivery', 'return_refund', 'privacy', 'weight_substitution'].includes(policyType)) {
        throw new DomainError('INVALID_POLICY_TYPE', 'Loại chính sách không hợp lệ.', 400);
      }
      if (title.length < 2 || title.length > 120) {
        throw new DomainError('INVALID_POLICY_TITLE', 'Tiêu đề chính sách phải từ 2 đến 120 ký tự.', 400);
      }
      if (contentMarkdown.length < 10 || contentMarkdown.length > 8000) {
        throw new DomainError('INVALID_POLICY_CONTENT', 'Nội dung chính sách phải từ 10 đến 8000 ký tự.', 400);
      }

      const published = await withTransaction(pool, async (db) => {
        const { rows: existing } = await db.query(
          `SELECT id, version_number, status
           FROM public.policy_versions
           WHERE policy_type = $1
           ORDER BY version_number DESC
           FOR UPDATE`,
          [policyType]
        );
        const maxVer = existing.reduce((m, r) => Math.max(m, Number(r.version_number || 0)), 0);
        const nextVer = maxVer + 1;

        await db.query(
          `UPDATE public.policy_versions
           SET status = 'archived'
           WHERE policy_type = $1 AND status = 'published'`,
          [policyType]
        );

        const { rows: [row] } = await db.query(
          `INSERT INTO public.policy_versions (
             policy_type, version_number, status, title, content_markdown, effective_from, created_by
           ) VALUES ($1, $2, 'published', $3, $4, now(), $5)
           RETURNING id, policy_type, version_number, status, title, content_markdown, effective_from, created_at`,
          [policyType, nextVer, title, contentMarkdown, req.staff.id]
        );

        await audit(
          db,
          req.staff,
          'policy.publish',
          'policy_version',
          `${policyType}:v${nextVer}`,
          title,
          null,
          { policy_type: policyType, version_number: nextVer },
          req.branchId
        );
        return row;
      });

      res.status(201).json(published);
    })
  );

  // 31. Promotions Workspace & 1-Click Toggle
  router.get(
    '/promotions/workspace',
    requireBranch(['owner', 'branch_manager', 'content_editor', 'cskh', 'accountant']),
    handler(async (req, res) => {
      requireSingleBranch(req.branchId);
      const { rows } = await pool.query(
        `SELECT
           code, title, description, promo_type, percent_off, fixed_amount_vnd,
           min_subtotal_vnd, max_discount_vnd, max_total_uses, used_count,
           starts_at, expires_at, active, created_at, updated_at
         FROM public.promotions
         WHERE applicable_branch_ids IS NULL OR $1 = ANY(applicable_branch_ids)
         ORDER BY active DESC, created_at DESC, code ASC`,
        [req.branchId]
      );
      res.json({ promotions: rows });
    })
  );

  router.post(
    '/promotions/toggle',
    requireBranch(['owner', 'branch_manager', 'content_editor']),
    handler(async (req, res) => {
      requireSingleBranch(req.branchId);
      const code = String(req.body?.code || '').trim().toUpperCase();
      const active = Boolean(req.body?.active);
      if (!code) throw new DomainError('INVALID_PROMO', 'Thiếu mã khuyến mại.', 400);

      const result = await withTransaction(pool, async (db) => {
        const { rows: [before] } = await db.query(
          'SELECT code, active FROM public.promotions WHERE code = $1 FOR UPDATE',
          [code]
        );
        if (!before) throw new DomainError('PROMO_NOT_FOUND', 'Không tìm thấy mã khuyến mại.', 404);
        await db.query(
          'UPDATE public.promotions SET active = $2, updated_at = now() WHERE code = $1',
          [code, active]
        );
        await audit(
          db,
          req.staff,
          'promotion.toggle',
          'promotion',
          code,
          active ? 'Kích hoạt mã khuyến mại' : 'Tạm tắt mã khuyến mại',
          { active: before.active },
          { active },
          req.branchId
        );
        return { code, active };
      });
      res.json(result);
    })
  );

  // 32. Staff Management Workspace, Upsert (scrypt password) & Session Revocation
  router.get(
    '/staff/workspace',
    requireBranch(['owner', 'branch_manager', 'accountant']),
    handler(async (req, res) => {
      requireSingleBranch(req.branchId);
      const { rows } = await pool.query(
        `SELECT
           u.id, u.email, u.phone, u.full_name, u.is_owner,
           u.can_search_customer_phone, u.status, u.session_version,
           u.last_login_at, u.created_at,
           COALESCE(
             ARRAY_AGG(DISTINCT r.role) FILTER (WHERE r.role IS NOT NULL),
             '{}'::text[]
           ) AS roles,
           (
             SELECT COUNT(*)::int FROM public.staff_sessions s
             WHERE s.staff_id = u.id AND s.revoked_at IS NULL AND s.expires_at > now()
               AND s.session_version = u.session_version
           ) AS active_sessions
         FROM public.staff_users u
         LEFT JOIN public.staff_branch_roles r ON r.staff_id = u.id AND r.branch_id = $1
         WHERE u.is_owner = true OR EXISTS (
           SELECT 1 FROM public.staff_branch_roles rb WHERE rb.staff_id = u.id AND rb.branch_id = $1
         )
         GROUP BY u.id
         ORDER BY u.is_owner DESC, (u.status = 'active') DESC, u.full_name ASC`,
        [req.branchId]
      );
      res.json({ staff: rows });
    })
  );

  router.post(
    '/staff/upsert',
    requireBranch(['owner', 'branch_manager']),
    handler(async (req, res) => {
      requireSingleBranch(req.branchId);
      const ALLOWED_ROLES = [
        'owner',
        'branch_manager',
        'picker',
        'warehouse',
        'shipper',
        'cskh',
        'accountant',
        'content_editor',
      ];
      const b = req.body ?? {};
      const mode = b.mode === 'edit' ? 'edit' : 'create';
      const fullName = String(b.fullName || '').trim();
      const email = String(b.email || '').trim().toLowerCase();
      const rawPhone = String(b.phone || '').trim();
      const phone = rawPhone ? rawPhone : null;
      const password = typeof b.password === 'string' ? b.password : '';
      const status = ['active', 'locked', 'disabled'].includes(b.status) ? b.status : 'active';
      const canSearchPhone = Boolean(b.canSearchCustomerPhone);
      const incomingRoles = Array.isArray(b.roles) ? b.roles.map(String) : [];
      const roles = [...new Set(incomingRoles.filter((r) => ALLOWED_ROLES.includes(r)))];

      if (fullName.length < 2 || fullName.length > 100) {
        throw new DomainError('INVALID_STAFF_NAME', 'Họ tên nhân viên phải từ 2 đến 100 ký tự.', 400);
      }
      if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email) || email.length > 320) {
        throw new DomainError('INVALID_EMAIL', 'Nhập địa chỉ email nhân sự hợp lệ.', 400);
      }
      if (roles.includes('owner') && !req.staff.is_owner) {
        throw new DomainError('OWNER_ONLY', 'Chỉ Chủ cửa hàng mới được gán vai trò Owner.', 403);
      }
      if (roles.length === 0) {
        throw new DomainError('ROLES_REQUIRED', 'Chọn ít nhất 1 vai trò tại chi nhánh cho nhân sự.', 400);
      }
      if (mode === 'create' && (password.length < 6 || password.length > 128)) {
        throw new DomainError('INVALID_PASSWORD', 'Mật khẩu khởi tạo phải từ 6 đến 128 ký tự.', 400);
      }
      if (mode === 'edit' && password && (password.length < 6 || password.length > 128)) {
        throw new DomainError('INVALID_PASSWORD', 'Mật khẩu mới phải từ 6 đến 128 ký tự.', 400);
      }

      let passwordHash = null;
      if (password) {
        const salt = randomBytes(16).toString('hex');
        const derived = await scryptAsync(password, salt, 64);
        passwordHash = `scrypt$${salt}$${Buffer.from(derived).toString('hex')}`;
      }

      const saved = await withTransaction(pool, async (db) => {
        if (mode === 'create') {
          const { rows: emailClash } = await db.query('SELECT id FROM public.staff_users WHERE email = $1', [email]);
          if (emailClash.length > 0) {
            throw new DomainError('DUPLICATE_EMAIL', `Email "${email}" đã tồn tại trên hệ thống.`, 409);
          }
          if (phone) {
            const { rows: phoneClash } = await db.query('SELECT id FROM public.staff_users WHERE phone = $1', [phone]);
            if (phoneClash.length > 0) {
              throw new DomainError('DUPLICATE_PHONE', 'Số điện thoại này đã được gán cho tài khoản khác.', 409);
            }
          }

          const isOwnerFlag = Boolean(req.staff.is_owner && roles.includes('owner'));
          const { rows: [user] } = await db.query(
            `INSERT INTO public.staff_users (
               email, phone, full_name, password_hash, is_owner, can_search_customer_phone, status
             ) VALUES ($1, $2, $3, $4, $5, $6, $7)
             RETURNING id, email, phone, full_name, is_owner, can_search_customer_phone, status, session_version`,
            [email, phone, fullName, passwordHash, isOwnerFlag, canSearchPhone, status]
          );

          for (const role of roles) {
            await db.query(
              `INSERT INTO public.staff_branch_roles (staff_id, branch_id, role)
               VALUES ($1, $2, $3) ON CONFLICT DO NOTHING`,
              [user.id, req.branchId, role]
            );
          }

          await audit(
            db,
            req.staff,
            'staff.create',
            'staff_user',
            user.id,
            `Cấp tài khoản nhân sự: ${fullName}`,
            null,
            { email, roles, status, canSearchPhone },
            req.branchId
          );
          return { ...user, roles };
        }

        const staffId = String(b.id || '').trim();
        if (!staffId) throw new DomainError('STAFF_ID_REQUIRED', 'Thiếu mã nhân sự cần cập nhật.', 400);
        const { rows: [before] } = await db.query(
          'SELECT * FROM public.staff_users WHERE id = $1 FOR UPDATE',
          [staffId]
        );
        if (!before) throw new DomainError('STAFF_NOT_FOUND', 'Không tìm thấy tài khoản nhân sự.', 404);
        if (before.is_owner && !req.staff.is_owner) {
          throw new DomainError('OWNER_ONLY', 'Chỉ Chủ cửa hàng mới được chỉnh sửa tài khoản Owner.', 403);
        }
        if (before.id === req.staff.id && status !== 'active') {
          throw new DomainError('CANNOT_LOCK_SELF', 'Không thể tự khóa tài khoản đang đăng nhập của chính bạn.', 409);
        }

        const { rows: emailClash } = await db.query(
          'SELECT id FROM public.staff_users WHERE email = $1 AND id <> $2',
          [email, staffId]
        );
        if (emailClash.length > 0) {
          throw new DomainError('DUPLICATE_EMAIL', `Email "${email}" đã thuộc tài khoản khác.`, 409);
        }
        if (phone) {
          const { rows: phoneClash } = await db.query(
            'SELECT id FROM public.staff_users WHERE phone = $1 AND id <> $2',
            [phone, staffId]
          );
          if (phoneClash.length > 0) {
            throw new DomainError('DUPLICATE_PHONE', 'Số điện thoại này đã thuộc tài khoản khác.', 409);
          }
        }

        const isOwnerFlag = req.staff.is_owner ? roles.includes('owner') : before.is_owner;
        const shouldBumpSession = Boolean(passwordHash) || status !== 'active';

        const { rows: [user] } = await db.query(
          `UPDATE public.staff_users
           SET email = $2,
               phone = $3,
               full_name = $4,
               password_hash = COALESCE($5, password_hash),
               is_owner = $6,
               can_search_customer_phone = $7,
               status = $8,
               session_version = session_version + CASE WHEN $9 THEN 1 ELSE 0 END,
               updated_at = now()
           WHERE id = $1
           RETURNING id, email, phone, full_name, is_owner, can_search_customer_phone, status, session_version`,
          [staffId, email, phone, fullName, passwordHash, isOwnerFlag, canSearchPhone, status, shouldBumpSession]
        );

        if (shouldBumpSession) {
          await db.query(
            `UPDATE public.staff_sessions SET revoked_at = now()
             WHERE staff_id = $1 AND revoked_at IS NULL`,
            [staffId]
          );
        }

        await db.query(
          'DELETE FROM public.staff_branch_roles WHERE staff_id = $1 AND branch_id = $2',
          [staffId, req.branchId]
        );
        for (const role of roles) {
          await db.query(
            `INSERT INTO public.staff_branch_roles (staff_id, branch_id, role)
             VALUES ($1, $2, $3) ON CONFLICT DO NOTHING`,
            [staffId, req.branchId, role]
          );
        }

        await audit(
          db,
          req.staff,
          passwordHash ? 'staff.reset_password' : 'staff.update',
          'staff_user',
          staffId,
          passwordHash ? `Đặt lại mật khẩu & cập nhật quyền: ${fullName}` : `Cập nhật quyền: ${fullName}`,
          { email: before.email, status: before.status, can_search_customer_phone: before.can_search_customer_phone },
          { email, roles, status, canSearchPhone, passwordReset: Boolean(passwordHash) },
          req.branchId
        );
        return { ...user, roles };
      });

      res.status(mode === 'create' ? 201 : 200).json(saved);
    })
  );

  router.post(
    '/staff/revoke-sessions',
    requireBranch(['owner', 'branch_manager']),
    handler(async (req, res) => {
      requireSingleBranch(req.branchId);
      const staffId = String(req.body?.staffId || '').trim();
      const lockAccount = Boolean(req.body?.lockAccount);
      if (!staffId) throw new DomainError('STAFF_ID_REQUIRED', 'Thiếu mã nhân sự.', 400);

      const updated = await withTransaction(pool, async (db) => {
        const { rows: [target] } = await db.query(
          'SELECT id, full_name, is_owner, status FROM public.staff_users WHERE id = $1 FOR UPDATE',
          [staffId]
        );
        if (!target) throw new DomainError('STAFF_NOT_FOUND', 'Không tìm thấy nhân sự.', 404);
        if (target.is_owner && !req.staff.is_owner) {
          throw new DomainError('OWNER_ONLY', 'Chỉ Chủ cửa hàng mới được thu hồi phiên của Owner.', 403);
        }
        if (target.id === req.staff.id && lockAccount) {
          throw new DomainError('CANNOT_LOCK_SELF', 'Không thể tự khóa tài khoản đang đăng nhập.', 409);
        }

        const nextStatus = lockAccount ? 'locked' : target.status;
        await db.query(
          `UPDATE public.staff_users
           SET session_version = session_version + 1,
               status = $2,
               updated_at = now()
           WHERE id = $1`,
          [staffId, nextStatus]
        );
        await db.query(
          'UPDATE public.staff_sessions SET revoked_at = now() WHERE staff_id = $1 AND revoked_at IS NULL',
          [staffId]
        );
        await audit(
          db,
          req.staff,
          lockAccount ? 'staff.lock_account' : 'staff.revoke_sessions',
          'staff_user',
          staffId,
          lockAccount ? `Khóa tài khoản: ${target.full_name}` : `Đăng xuất từ xa mọi thiết bị: ${target.full_name}`,
          { status: target.status },
          { status: nextStatus, sessionsRevoked: true },
          req.branchId
        );
        return { staffId, status: nextStatus };
      });
      res.json(updated);
    })
  );

  // 33. COD Shift Reconciliation Workspace, Reconcile & Resolve Variance
  router.get(
    '/cod/workspace',
    requireBranch(['owner', 'branch_manager', 'accountant', 'shipper']),
    handler(async (req, res) => {
      requireSingleBranch(req.branchId);
      const [pendingRes, recRes] = await Promise.all([
        pool.query(
          `SELECT
             s.id AS shipment_id,
             s.order_id,
             s.shipper_staff_id,
             s.shipper_name,
             s.shipper_phone,
             GREATEST(s.cod_collected_vnd, s.cod_expected_vnd, o.final_payable_vnd)::int AS expected_vnd,
             COALESCE(s.completed_at, o.completed_at, o.updated_at) AS completed_at,
             o.recipient_name
           FROM public.delivery_shipments s
           JOIN public.orders o ON o.id = s.order_id
           WHERE o.branch_id = $1
             AND o.payment_method = 'cod'
             AND o.order_status = 'completed'
             AND NOT EXISTS (
               SELECT 1 FROM public.cod_reconciliation_items cri WHERE cri.shipment_id = s.id
             )
           ORDER BY s.shipper_name ASC, completed_at DESC`,
          [req.branchId]
        ),
        pool.query(
          `SELECT
             r.id, r.shipper_name, r.expected_total_vnd, r.handed_over_total_vnd,
             r.variance_vnd, r.status, r.note, r.created_at, r.closed_at,
             COUNT(i.shipment_id)::int AS shipment_count
           FROM public.cod_reconciliations r
           LEFT JOIN public.cod_reconciliation_items i ON i.reconciliation_id = r.id
           WHERE r.branch_id = $1
           GROUP BY r.id
           ORDER BY r.created_at DESC
           LIMIT 50`,
          [req.branchId]
        ),
      ]);
      res.json({
        pendingShipments: pendingRes.rows,
        reconciliations: recRes.rows,
      });
    })
  );

  router.post(
    '/cod/reconcile',
    requireBranch(['owner', 'branch_manager', 'accountant']),
    handler(async (req, res) => {
      requireSingleBranch(req.branchId);
      const b = req.body ?? {};
      const shipmentIds = Array.isArray(b.shipmentIds) ? [...new Set(b.shipmentIds.map(String).filter(Boolean))] : [];
      const handedOverTotalVnd = Math.round(Number(b.handedOverTotalVnd ?? -1));
      const note = String(b.note || '').trim().slice(0, 400);

      if (shipmentIds.length === 0) {
        throw new DomainError('SHIPMENTS_REQUIRED', 'Chọn ít nhất 1 vận đơn COD để chốt ca bàn giao.', 400);
      }
      if (!Number.isSafeInteger(handedOverTotalVnd) || handedOverTotalVnd < 0) {
        throw new DomainError('INVALID_HANDED_OVER', 'Số tiền thực nhận phải là số nguyên không âm.', 400);
      }

      const created = await withTransaction(pool, async (db) => {
        const { rows: items } = await db.query(
          `SELECT
             s.id AS shipment_id, s.order_id, s.shipper_staff_id, s.shipper_name,
             GREATEST(s.cod_collected_vnd, s.cod_expected_vnd, o.final_payable_vnd)::bigint AS expected_vnd
           FROM public.delivery_shipments s
           JOIN public.orders o ON o.id = s.order_id
           WHERE s.id = ANY($1::text[])
             AND o.branch_id = $2
             AND o.payment_method = 'cod'
             AND o.order_status = 'completed'
           FOR UPDATE OF s, o`,
          [shipmentIds, req.branchId]
        );
        if (items.length !== shipmentIds.length) {
          throw new DomainError('INVALID_SHIPMENTS', 'Một số vận đơn không thuộc chi nhánh hoặc chưa hoàn tất giao COD.', 409);
        }

        const { rows: dupes } = await db.query(
          'SELECT shipment_id FROM public.cod_reconciliation_items WHERE shipment_id = ANY($1::text[])',
          [shipmentIds]
        );
        if (dupes.length > 0) {
          throw new DomainError('ALREADY_RECONCILED', 'Có vận đơn đã được chốt ca đối soát trước đó.', 409);
        }

        const shipperName = String(b.shipperName || items[0].shipper_name || 'Shipper').trim();
        const shipperStaffId = items[0].shipper_staff_id || null;
        const expectedTotalVnd = items.reduce((sum, it) => sum + Number(it.expected_vnd || 0), 0);
        const variance = handedOverTotalVnd - expectedTotalVnd;
        const status = variance === 0 ? 'closed' : 'variance_open';
        const stamp = new Date().toISOString().slice(2, 10).replace(/-/g, '');
        const recId = `COD-${stamp}-${randomUUID().slice(0, 5).toUpperCase()}`;

        const { rows: [rec] } = await db.query(
          `INSERT INTO public.cod_reconciliations (
             id, branch_id, shipper_staff_id, shipper_name, expected_total_vnd,
             handed_over_total_vnd, status, variance_assignee_id, note, reconciled_by, closed_at
           ) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11)
           RETURNING id, shipper_name, expected_total_vnd, handed_over_total_vnd, variance_vnd, status, note, created_at, closed_at`,
          [
            recId,
            req.branchId,
            shipperStaffId,
            shipperName,
            expectedTotalVnd,
            handedOverTotalVnd,
            status,
            variance === 0 ? null : req.staff.id,
            note || (variance === 0 ? 'Đã thu đủ tiền mặt COD theo ca' : 'Đang ghi nhận chênh lệch tiền mặt COD'),
            req.staff.id,
            variance === 0 ? new Date() : null,
          ]
        );

        let remainingToAllocate = handedOverTotalVnd;
        for (let i = 0; i < items.length; i++) {
          const it = items[i];
          const exp = Number(it.expected_vnd || 0);
          const actual =
            i === items.length - 1
              ? Math.max(0, remainingToAllocate)
              : Math.min(exp, Math.max(0, remainingToAllocate));
          remainingToAllocate -= actual;
          await db.query(
            `INSERT INTO public.cod_reconciliation_items (
               reconciliation_id, shipment_id, order_id, expected_vnd, actual_handed_over_vnd
             ) VALUES ($1, $2, $3, $4, $5)`,
            [recId, it.shipment_id, it.order_id, exp, actual]
          );
        }

        const orderIds = items.map((it) => it.order_id);
        await db.query(
          `UPDATE public.orders
           SET cod_reconciliation_status = $2, updated_at = now()
           WHERE id = ANY($1::text[])`,
          [orderIds, variance === 0 ? 'reconciled' : 'variance_open']
        );

        await audit(
          db,
          req.staff,
          'cod.reconcile',
          'cod_reconciliation',
          recId,
          `Chốt ca COD (${shipperName}) · Chênh lệch ${variance} ₫`,
          null,
          rec,
          req.branchId
        );
        return rec;
      });
      res.status(201).json(created);
    })
  );

  router.post(
    '/cod/resolve-variance',
    requireBranch(['owner', 'branch_manager', 'accountant']),
    handler(async (req, res) => {
      requireSingleBranch(req.branchId);
      const recId = String(req.body?.reconciliationId || '').trim();
      const note = String(req.body?.note || '').trim().slice(0, 400);
      const adjustedHanded =
        req.body?.handedOverTotalVnd != null && req.body.handedOverTotalVnd !== ''
          ? Math.max(0, Math.round(Number(req.body.handedOverTotalVnd)))
          : null;
      if (!recId) throw new DomainError('RECONCILIATION_ID_REQUIRED', 'Thiếu mã biên bản COD.', 400);
      if (!note) throw new DomainError('NOTE_REQUIRED', 'Nhập ghi chú xử lý chênh lệch trước khi đóng ca.', 400);

      const updated = await withTransaction(pool, async (db) => {
        const { rows: [before] } = await db.query(
          'SELECT * FROM public.cod_reconciliations WHERE id = $1 AND branch_id = $2 FOR UPDATE',
          [recId, req.branchId]
        );
        if (!before) throw new DomainError('RECONCILIATION_NOT_FOUND', 'Không tìm thấy biên bản COD.', 404);

        const { rows: [after] } = await db.query(
          `UPDATE public.cod_reconciliations
           SET handed_over_total_vnd = COALESCE($2, handed_over_total_vnd),
               status = 'closed',
               note = $3,
               closed_at = now()
           WHERE id = $1
           RETURNING id, shipper_name, expected_total_vnd, handed_over_total_vnd, variance_vnd, status, note, closed_at`,
          [recId, adjustedHanded, note]
        );

        await db.query(
          `UPDATE public.orders
           SET cod_reconciliation_status = 'reconciled', updated_at = now()
           WHERE id IN (SELECT order_id FROM public.cod_reconciliation_items WHERE reconciliation_id = $1)`,
          [recId]
        );

        await audit(
          db,
          req.staff,
          'cod.resolve_variance',
          'cod_reconciliation',
          recId,
          note,
          { status: before.status, handed_over_total_vnd: before.handed_over_total_vnd },
          after,
          req.branchId
        );
        return after;
      });
      res.json(updated);
    })
  );

  // 34. Group 1 — Safe Delete Endpoints (Products, Categories, Zones, Slots, Promotions)
  router.post(
    '/catalog/products/delete',
    requireBranch(['owner', 'branch_manager', 'warehouse', 'content_editor']),
    handler(async (req, res) => {
      requireSingleBranch(req.branchId);
      const id = String(req.body?.id || '').trim();
      if (!id) throw new DomainError('PRODUCT_ID_REQUIRED', 'Thiếu mã sản phẩm cần xóa.', 400);

      const deleted = await withTransaction(pool, async (db) => {
        const { rows: [prod] } = await db.query('SELECT id, sku_code, name FROM public.products WHERE id = $1 FOR UPDATE', [id]);
        if (!prod) throw new DomainError('PRODUCT_NOT_FOUND', 'Không tìm thấy sản phẩm.', 404);

        const [{ rows: [oi] }, { rows: [bt] }] = await Promise.all([
          db.query('SELECT COUNT(*)::int AS cnt FROM public.order_items WHERE product_id = $1', [id]),
          db.query('SELECT COUNT(*)::int AS cnt FROM public.inventory_batches WHERE product_id = $1', [id]),
        ]);
        if (oi.cnt > 0 || bt.cnt > 0) {
          throw new DomainError(
            'PRODUCT_IN_USE',
            'Sản phẩm đã phát sinh đơn hàng hoặc lô hạn dùng nên không thể xóa cứng. Vui lòng gạt nút Tắt bán.',
            409
          );
        }

        await db.query('DELETE FROM public.stock_movements WHERE product_id = $1', [id]);
        await db.query('DELETE FROM public.product_reviews WHERE product_id = $1', [id]);
        await db.query('DELETE FROM public.branch_products WHERE product_id = $1', [id]);
        await db.query('DELETE FROM public.products WHERE id = $1', [id]);

        await audit(db, req.staff, 'catalog.product_delete', 'product', id, `Xóa sản phẩm: ${prod.name}`, prod, null, req.branchId);
        return prod;
      });
      res.json({ deleted });
    })
  );

  router.post(
    '/catalog/categories/delete',
    requireBranch(['owner', 'branch_manager', 'content_editor']),
    handler(async (req, res) => {
      requireSingleBranch(req.branchId);
      const id = String(req.body?.id || '').trim();
      if (!id) throw new DomainError('CATEGORY_ID_REQUIRED', 'Thiếu mã ngành hàng cần xóa.', 400);

      const deleted = await withTransaction(pool, async (db) => {
        const { rows: [cat] } = await db.query('SELECT id, name FROM public.categories WHERE id = $1 FOR UPDATE', [id]);
        if (!cat) throw new DomainError('CATEGORY_NOT_FOUND', 'Không tìm thấy ngành hàng.', 404);

        const { rows: [used] } = await db.query('SELECT COUNT(*)::int AS cnt FROM public.products WHERE category_id = $1', [id]);
        if (used.cnt > 0) {
          throw new DomainError(
            'CATEGORY_IN_USE',
            `Ngành hàng đang chứa ${used.cnt} sản phẩm. Hãy chuyển sản phẩm sang ngành khác hoặc gạt nút Tắt hiển thị.`,
            409
          );
        }

        await db.query('DELETE FROM public.categories WHERE id = $1', [id]);
        await audit(db, req.staff, 'catalog.category_delete', 'category', id, `Xóa ngành hàng: ${cat.name}`, cat, null, req.branchId);
        return cat;
      });
      res.json({ deleted });
    })
  );

  router.post(
    '/operations/zones/delete',
    requireBranch(['owner', 'branch_manager']),
    handler(async (req, res) => {
      requireSingleBranch(req.branchId);
      const id = String(req.body?.id || '').trim();
      if (!id) throw new DomainError('ZONE_ID_REQUIRED', 'Thiếu mã vùng giao hàng cần xóa.', 400);

      const deleted = await withTransaction(pool, async (db) => {
        const { rows: [zone] } = await db.query(
          'SELECT id, name, code FROM public.delivery_zones WHERE id = $1 AND branch_id = $2 FOR UPDATE',
          [id, req.branchId]
        );
        if (!zone) throw new DomainError('ZONE_NOT_FOUND', 'Không tìm thấy vùng giao hàng.', 404);

        const { rows: [used] } = await db.query('SELECT COUNT(*)::int AS cnt FROM public.orders WHERE delivery_zone_id = $1', [id]);
        if (used.cnt > 0) {
          throw new DomainError(
            'ZONE_IN_USE',
            `Vùng giao "${zone.name}" đã gắn với ${used.cnt} đơn hàng lịch sử. Vui lòng gạt nút Tắt thay vì xóa.`,
            409
          );
        }

        await db.query('UPDATE public.checkout_quotes SET delivery_zone_id = NULL WHERE delivery_zone_id = $1', [id]);
        await db.query('DELETE FROM public.delivery_zones WHERE id = $1 AND branch_id = $2', [id, req.branchId]);
        await audit(db, req.staff, 'ops.zone_delete', 'delivery_zone', id, `Xóa vùng giao: ${zone.name}`, zone, null, req.branchId);
        return zone;
      });
      res.json({ deleted });
    })
  );

  router.post(
    '/operations/slots/delete',
    requireBranch(['owner', 'branch_manager']),
    handler(async (req, res) => {
      requireSingleBranch(req.branchId);
      const id = String(req.body?.id || '').trim();
      if (!id) throw new DomainError('SLOT_ID_REQUIRED', 'Thiếu mã khung giờ cần xóa.', 400);

      const deleted = await withTransaction(pool, async (db) => {
        const { rows: [slot] } = await db.query(
          'SELECT id, label FROM public.delivery_slot_templates WHERE id = $1 AND branch_id = $2 FOR UPDATE',
          [id, req.branchId]
        );
        if (!slot) throw new DomainError('SLOT_NOT_FOUND', 'Không tìm thấy khung giờ giao hàng.', 404);

        const { rows: [used] } = await db.query(
          `SELECT COUNT(*)::int AS cnt
           FROM public.delivery_slot_capacities c
           LEFT JOIN public.orders o ON o.slot_capacity_id = c.id
           WHERE c.slot_template_id = $1 AND (c.booked_count > 0 OR o.id IS NOT NULL)`,
          [id]
        );
        if (used.cnt > 0) {
          throw new DomainError(
            'SLOT_IN_USE',
            'Khung giờ đã có đơn hàng đặt lịch nên không thể xóa cứng. Vui lòng gạt nút Tắt.',
            409
          );
        }

        await db.query('DELETE FROM public.delivery_slot_capacities WHERE slot_template_id = $1', [id]);
        await db.query('DELETE FROM public.delivery_slot_templates WHERE id = $1 AND branch_id = $2', [id, req.branchId]);
        await audit(db, req.staff, 'ops.slot_delete', 'delivery_slot_template', id, `Xóa khung giờ: ${slot.label}`, slot, null, req.branchId);
        return slot;
      });
      res.json({ deleted });
    })
  );

  router.post(
    '/promotions/delete',
    requireBranch(['owner', 'branch_manager', 'content_editor']),
    handler(async (req, res) => {
      requireSingleBranch(req.branchId);
      const code = String(req.body?.code || '').trim().toUpperCase();
      if (!code) throw new DomainError('PROMO_CODE_REQUIRED', 'Thiếu mã khuyến mại cần xóa.', 400);

      const deleted = await withTransaction(pool, async (db) => {
        const { rows: [promo] } = await db.query(
          'SELECT code, title, used_count FROM public.promotions WHERE code = $1 FOR UPDATE',
          [code]
        );
        if (!promo) throw new DomainError('PROMO_NOT_FOUND', 'Không tìm thấy mã khuyến mại.', 404);

        const [{ rows: [ord] }, { rows: [red] }] = await Promise.all([
          db.query('SELECT COUNT(*)::int AS cnt FROM public.orders WHERE promo_code = $1', [code]),
          db.query('SELECT COUNT(*)::int AS cnt FROM public.promotion_redemptions WHERE promotion_code = $1', [code]),
        ]);
        if (promo.used_count > 0 || ord.cnt > 0 || red.cnt > 0) {
          throw new DomainError(
            'PROMO_IN_USE',
            `Mã "${code}" đã phát sinh lượt sử dụng nên không thể xóa cứng. Vui lòng gạt nút Tắt.`,
            409
          );
        }

        await db.query('DELETE FROM public.promotions WHERE code = $1', [code]);
        await audit(db, req.staff, 'promo.delete', 'promotion', code, `Xóa mã khuyến mại: ${code}`, promo, null, req.branchId);
        return promo;
      });
      res.json({ deleted });
    })
  );

  // 35. Group 2 — Inventory Batches (Date FEFO) CRUD + Dispose
  router.get(
    '/inventory/batches/workspace',
    requireBranch(['owner', 'branch_manager', 'warehouse', 'picker']),
    handler(async (req, res) => {
      requireSingleBranch(req.branchId);
      const [batchesRes, productsRes] = await Promise.all([
        pool.query(
          `SELECT
             b.id, b.product_id, b.batch_code, b.storage_mode, b.status,
             b.received_at, b.expires_at, b.near_expiry_warn_days,
             b.initial_qty, b.remaining_qty, b.unit_cost_vnd, b.markdown_pct, b.note,
             p.name AS product_name, p.sku_code, p.unit_label
           FROM public.inventory_batches b
           JOIN public.products p ON p.id = b.product_id
           WHERE b.branch_id = $1
           ORDER BY (b.status = 'sellable') DESC, b.expires_at ASC`,
          [req.branchId]
        ),
        pool.query(
          `SELECT p.id, p.sku_code, p.name, p.unit_label, bp.on_hand_qty
           FROM public.products p
           JOIN public.branch_products bp ON bp.product_id = p.id AND bp.branch_id = $1
           WHERE p.active = true
           ORDER BY p.name ASC`,
          [req.branchId]
        ),
      ]);
      res.json({ batches: batchesRes.rows, products: productsRes.rows });
    })
  );

  router.post(
    '/inventory/batches/upsert',
    requireBranch(['owner', 'branch_manager', 'warehouse']),
    handler(async (req, res) => {
      requireSingleBranch(req.branchId);
      const b = req.body || {};
      const mode = b.mode === 'edit' ? 'edit' : 'create';
      const productId = String(b.productId || '').trim();
      const batchCode = String(b.batchCode || '').trim().toUpperCase();
      const expiresAtRaw = String(b.expiresAt || '').trim();
      const nearExpiryWarnDays = Math.min(365, Math.max(1, Math.round(Number(b.nearExpiryWarnDays ?? 30))));
      const unitCostVnd = Math.max(0, Math.round(Number(b.unitCostVnd ?? 0)));
      const markdownPct = Math.min(90, Math.max(0, Math.round(Number(b.markdownPct ?? 0))));
      const status = ['sellable', 'quarantined', 'expired', 'disposed'].includes(b.status) ? b.status : 'sellable';
      const storageMode = ['ambient', 'chilled'].includes(b.storageMode) ? b.storageMode : 'ambient';
      const note = String(b.note || '').trim();
      const syncStock = b.syncStock !== false;

      if (!batchCode) throw new DomainError('BATCH_CODE_REQUIRED', 'Nhập mã lô hàng (VD: LOT-2026-08).', 400);
      const expDate = new Date(expiresAtRaw);
      if (!expiresAtRaw || Number.isNaN(expDate.getTime())) {
        throw new DomainError('INVALID_EXPIRY', 'Chọn ngày hết hạn (Date) hợp lệ.', 400);
      }

      const saved = await withTransaction(pool, async (db) => {
        if (mode === 'create') {
          if (!productId) throw new DomainError('PRODUCT_ID_REQUIRED', 'Chọn sản phẩm cho lô hàng.', 400);
          const initialQty = Math.round(Number(b.initialQty ?? 0));
          if (!Number.isFinite(initialQty) || initialQty <= 0) {
            throw new DomainError('INVALID_QTY', 'Số lượng nhập lô phải lớn hơn 0.', 400);
          }

          const { rows: [dup] } = await db.query(
            'SELECT id FROM public.inventory_batches WHERE branch_id = $1 AND product_id = $2 AND batch_code = $3',
            [req.branchId, productId, batchCode]
          );
          if (dup) throw new DomainError('DUPLICATE_BATCH', `Mã lô "${batchCode}" đã tồn tại cho sản phẩm này.`, 409);

          const { rows: [created] } = await db.query(
            `INSERT INTO public.inventory_batches (
               branch_id, product_id, batch_code, storage_mode, status,
               expires_at, near_expiry_warn_days, initial_qty, remaining_qty,
               unit_cost_vnd, markdown_pct, note
             ) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $8, $9, $10, $11)
             RETURNING *`,
            [req.branchId, productId, batchCode, storageMode, status, expDate.toISOString(), nearExpiryWarnDays, initialQty, unitCostVnd, markdownPct, note]
          );

          if (syncStock && status === 'sellable') {
            const { rows: [bp] } = await db.query(
              'SELECT * FROM public.branch_products WHERE branch_id = $1 AND product_id = $2 FOR UPDATE',
              [req.branchId, productId]
            );
            if (bp) {
              const { rows: [afterBp] } = await db.query(
                `UPDATE public.branch_products SET on_hand_qty = on_hand_qty + $3, updated_at = now()
                 WHERE branch_id = $1 AND product_id = $2 RETURNING *`,
                [req.branchId, productId, initialQty]
              );
              await db.query(
                `INSERT INTO public.stock_movements (
                   idempotency_key, branch_id, product_id, bucket, movement_type,
                   qty_delta, on_hand_after, reserved_after, quarantined_after, available_after,
                   reference_type, reference_id, reason, actor_staff_id, actor_label
                 ) VALUES ($1, $2, $3, 'on_hand', 'receipt', $4, $5, $6, $7, $8, 'inventory_batch', $9, $10, $11, $12)`,
                [
                  `batch-in:${created.id}`,
                  req.branchId,
                  productId,
                  initialQty,
                  afterBp.on_hand_qty,
                  afterBp.reserved_qty,
                  afterBp.quarantined_qty,
                  afterBp.available_qty,
                  created.id,
                  `Nhập lô Date ${batchCode} (+${initialQty})`,
                  req.staff.id,
                  req.staff.full_name || req.staff.email,
                ]
              );
            }
          }

          await audit(db, req.staff, 'inventory.batch_create', 'inventory_batch', created.id, `Nhập lô ${batchCode}`, null, created, req.branchId);
          return created;
        }

        const id = String(b.id || '').trim();
        if (!id) throw new DomainError('BATCH_ID_REQUIRED', 'Thiếu mã ID lô hàng cần cập nhật.', 400);
        const { rows: [before] } = await db.query(
          'SELECT * FROM public.inventory_batches WHERE id = $1 AND branch_id = $2 FOR UPDATE',
          [id, req.branchId]
        );
        if (!before) throw new DomainError('BATCH_NOT_FOUND', 'Không tìm thấy lô hàng.', 404);

        const nextRemaining = Math.round(Number(b.remainingQty ?? before.remaining_qty));
        const nextInitial = Math.max(before.initial_qty, nextRemaining);
        if (!Number.isFinite(nextRemaining) || nextRemaining < 0) {
          throw new DomainError('INVALID_QTY', 'Số lượng tồn trong lô không được âm.', 400);
        }

        const { rows: [after] } = await db.query(
          `UPDATE public.inventory_batches
           SET batch_code = $3,
               storage_mode = $4,
               status = $5,
               expires_at = $6,
               near_expiry_warn_days = $7,
               initial_qty = $8,
               remaining_qty = $9,
               unit_cost_vnd = $10,
               markdown_pct = $11,
               note = $12
           WHERE id = $1 AND branch_id = $2
           RETURNING *`,
          [id, req.branchId, batchCode, storageMode, status, expDate.toISOString(), nearExpiryWarnDays, nextInitial, nextRemaining, unitCostVnd, markdownPct, note]
        );

        const delta = nextRemaining - before.remaining_qty;
        if (syncStock && delta !== 0) {
          const { rows: [bp] } = await db.query(
            'SELECT * FROM public.branch_products WHERE branch_id = $1 AND product_id = $2 FOR UPDATE',
            [req.branchId, before.product_id]
          );
          if (bp) {
            const minAllowed = bp.reserved_qty + bp.quarantined_qty;
            const nextOnHand = Math.max(minAllowed, bp.on_hand_qty + delta);
            const appliedDelta = nextOnHand - bp.on_hand_qty;
            if (appliedDelta !== 0) {
              const { rows: [afterBp] } = await db.query(
                `UPDATE public.branch_products SET on_hand_qty = $3, updated_at = now()
                 WHERE branch_id = $1 AND product_id = $2 RETURNING *`,
                [req.branchId, before.product_id, nextOnHand]
              );
              await db.query(
                `INSERT INTO public.stock_movements (
                   idempotency_key, branch_id, product_id, bucket, movement_type,
                   qty_delta, on_hand_after, reserved_after, quarantined_after, available_after,
                   reference_type, reference_id, reason, actor_staff_id, actor_label
                 ) VALUES ($1, $2, $3, 'on_hand', 'adjustment', $4, $5, $6, $7, $8, 'inventory_batch', $9, $10, $11, $12)`,
                [
                  `batch-adj:${id}:${randomUUID()}`,
                  req.branchId,
                  before.product_id,
                  appliedDelta,
                  afterBp.on_hand_qty,
                  afterBp.reserved_qty,
                  afterBp.quarantined_qty,
                  afterBp.available_qty,
                  id,
                  `Điều chỉnh SL lô ${batchCode} (${appliedDelta > 0 ? '+' : ''}${appliedDelta})`,
                  req.staff.id,
                  req.staff.full_name || req.staff.email,
                ]
              );
            }
          }
        }

        await audit(db, req.staff, 'inventory.batch_update', 'inventory_batch', id, `Cập nhật lô ${batchCode}`, before, after, req.branchId);
        return after;
      });
      res.json(saved);
    })
  );

  router.post(
    '/inventory/batches/dispose',
    requireBranch(['owner', 'branch_manager', 'warehouse']),
    handler(async (req, res) => {
      requireSingleBranch(req.branchId);
      const id = String(req.body?.id || '').trim();
      const reason = String(req.body?.reason || 'Xuất hủy lô hết hạn / hư hỏng').trim();
      if (!id) throw new DomainError('BATCH_ID_REQUIRED', 'Thiếu mã lô hàng.', 400);

      const updated = await withTransaction(pool, async (db) => {
        const { rows: [before] } = await db.query(
          'SELECT * FROM public.inventory_batches WHERE id = $1 AND branch_id = $2 FOR UPDATE',
          [id, req.branchId]
        );
        if (!before) throw new DomainError('BATCH_NOT_FOUND', 'Không tìm thấy lô hàng.', 404);

        const { rows: [after] } = await db.query(
          `UPDATE public.inventory_batches
           SET status = 'disposed', remaining_qty = 0, note = $3
           WHERE id = $1 AND branch_id = $2
           RETURNING *`,
          [id, req.branchId, reason]
        );

        if (before.remaining_qty > 0) {
          const { rows: [bp] } = await db.query(
            'SELECT * FROM public.branch_products WHERE branch_id = $1 AND product_id = $2 FOR UPDATE',
            [req.branchId, before.product_id]
          );
          if (bp) {
            const minAllowed = bp.reserved_qty + bp.quarantined_qty;
            const nextOnHand = Math.max(minAllowed, bp.on_hand_qty - before.remaining_qty);
            const appliedDelta = nextOnHand - bp.on_hand_qty;
            if (appliedDelta !== 0) {
              const { rows: [afterBp] } = await db.query(
                `UPDATE public.branch_products SET on_hand_qty = $3, updated_at = now()
                 WHERE branch_id = $1 AND product_id = $2 RETURNING *`,
                [req.branchId, before.product_id, nextOnHand]
              );
              await db.query(
                `INSERT INTO public.stock_movements (
                   idempotency_key, branch_id, product_id, bucket, movement_type,
                   qty_delta, on_hand_after, reserved_after, quarantined_after, available_after,
                   reference_type, reference_id, reason, actor_staff_id, actor_label
                 ) VALUES ($1, $2, $3, 'on_hand', 'disposal', $4, $5, $6, $7, $8, 'inventory_batch', $9, $10, $11, $12)`,
                [
                  `batch-disp:${id}:${randomUUID()}`,
                  req.branchId,
                  before.product_id,
                  appliedDelta,
                  afterBp.on_hand_qty,
                  afterBp.reserved_qty,
                  afterBp.quarantined_qty,
                  afterBp.available_qty,
                  id,
                  `Xuất hủy lô ${before.batch_code}: ${reason}`,
                  req.staff.id,
                  req.staff.full_name || req.staff.email,
                ]
              );
            }
          }
        }

        await audit(db, req.staff, 'inventory.batch_dispose', 'inventory_batch', id, reason, before, after, req.branchId);
        return after;
      });
      res.json(updated);
    })
  );

  router.post(
    '/inventory/batches/delete',
    requireBranch(['owner', 'branch_manager', 'warehouse']),
    handler(async (req, res) => {
      requireSingleBranch(req.branchId);
      const id = String(req.body?.id || '').trim();
      if (!id) throw new DomainError('BATCH_ID_REQUIRED', 'Thiếu mã lô hàng cần xóa.', 400);

      const deleted = await withTransaction(pool, async (db) => {
        const { rows: [before] } = await db.query(
          'SELECT * FROM public.inventory_batches WHERE id = $1 AND branch_id = $2 FOR UPDATE',
          [id, req.branchId]
        );
        if (!before) throw new DomainError('BATCH_NOT_FOUND', 'Không tìm thấy lô hàng.', 404);

        const { rows: [picks] } = await db.query(
          'SELECT COUNT(*)::int AS cnt FROM public.order_item_picks WHERE batch_id = $1',
          [id]
        );
        if (picks.cnt > 0) {
          throw new DomainError(
            'BATCH_IN_USE',
            'Lô hàng đã xuất nhặt cho đơn hàng nên không thể xóa cứng. Hãy dùng chức năng Xuất hủy.',
            409
          );
        }

        if (before.remaining_qty > 0 && before.status === 'sellable') {
          const { rows: [bp] } = await db.query(
            'SELECT * FROM public.branch_products WHERE branch_id = $1 AND product_id = $2 FOR UPDATE',
            [req.branchId, before.product_id]
          );
          if (bp) {
            const minAllowed = bp.reserved_qty + bp.quarantined_qty;
            const nextOnHand = Math.max(minAllowed, bp.on_hand_qty - before.remaining_qty);
            if (nextOnHand !== bp.on_hand_qty) {
              await db.query(
                'UPDATE public.branch_products SET on_hand_qty = $3, updated_at = now() WHERE branch_id = $1 AND product_id = $2',
                [req.branchId, before.product_id, nextOnHand]
              );
            }
          }
        }

        await db.query('DELETE FROM public.inventory_batches WHERE id = $1 AND branch_id = $2', [id, req.branchId]);
        await audit(db, req.staff, 'inventory.batch_delete', 'inventory_batch', id, `Xóa lô tạo nhầm ${before.batch_code}`, before, null, req.branchId);
        return before;
      });
      res.json({ deleted });
    })
  );

  // 36. Group 2 — Customers & Loyalty CRUD + Manual Points Adjust
  router.get(
    '/customers/workspace',
    requireBranch(['owner', 'branch_manager', 'cskh']),
    handler(async (req, res) => {
      requireSingleBranch(req.branchId);
      const [custRes, tiersRes] = await Promise.all([
        pool.query(
          `SELECT
             c.id,
             c.full_name,
             CASE
               WHEN c.phone_e164 IS NULL OR length(c.phone_e164) < 6 THEN 'Chưa có SĐT'
               ELSE left(c.phone_e164, 4) || '***' || right(c.phone_e164, 3)
             END AS phone_masked,
             c.risk_level,
             c.internal_tags,
             c.internal_note,
             c.created_at,
             COALESCE(la.tier_id, 'member') AS tier_id,
             COALESCE(lt.name, 'Thành viên') AS tier_name,
             COALESCE(la.points_balance, 0)::int AS points_balance,
             COALESCE(la.lifetime_spent_vnd, 0)::bigint AS lifetime_spent_vnd,
             COUNT(o.id)::int AS order_count
           FROM public.customers c
           LEFT JOIN public.loyalty_accounts la ON la.customer_id = c.id
           LEFT JOIN public.loyalty_tiers lt ON lt.id = la.tier_id
           LEFT JOIN public.orders o ON o.buyer_customer_id = c.id AND o.branch_id = $1
           GROUP BY c.id, la.tier_id, lt.name, la.points_balance, la.lifetime_spent_vnd
           ORDER BY c.created_at DESC
           LIMIT 200`,
          [req.branchId]
        ),
        pool.query('SELECT id, name, min_lifetime_spend_vnd FROM public.loyalty_tiers ORDER BY sort_order ASC'),
      ]);
      res.json({
        customers: custRes.rows,
        tiers: tiersRes.rows,
        canSearchPhone: Boolean(req.staff.can_search_customer_phone),
      });
    })
  );

  router.post(
    '/customers/upsert',
    requireBranch(['owner', 'branch_manager', 'cskh']),
    handler(async (req, res) => {
      requireSingleBranch(req.branchId);
      const b = req.body || {};
      const mode = b.mode === 'edit' ? 'edit' : 'create';
      const fullName = String(b.fullName || '').trim();
      const rawPhone = String(b.phone || '').replace(/[\s().-]/g, '');
      const phoneE164 = rawPhone
        ? rawPhone.startsWith('+84')
          ? rawPhone
          : rawPhone.startsWith('0')
            ? `+84${rawPhone.slice(1)}`
            : rawPhone
        : null;
      const riskLevel = ['normal', 'watch', 'cod_blocked'].includes(b.riskLevel) ? b.riskLevel : 'normal';
      const internalNote = String(b.internalNote || '').trim();
      const internalTags = Array.isArray(b.internalTags)
        ? b.internalTags.map((t) => String(t).trim()).filter(Boolean)
        : String(b.internalTags || '')
            .split(',')
            .map((t) => t.trim())
            .filter(Boolean);

      if (fullName.length < 2) {
        throw new DomainError('INVALID_NAME', 'Nhập họ tên khách hàng (tối thiểu 2 ký tự).', 400);
      }

      const saved = await withTransaction(pool, async (db) => {
        if (mode === 'create') {
          if (phoneE164) {
            const { rows: [dup] } = await db.query('SELECT id FROM public.customers WHERE phone_e164 = $1', [phoneE164]);
            if (dup) throw new DomainError('DUPLICATE_PHONE', 'Số điện thoại này đã tồn tại trên hệ thống khách hàng.', 409);
          }

          const { rows: [created] } = await db.query(
            `INSERT INTO public.customers (full_name, phone_e164, risk_level, internal_tags, internal_note)
             VALUES ($1, $2, $3, $4, $5)
             RETURNING id, full_name, risk_level, internal_tags, internal_note, created_at`,
            [fullName, phoneE164, riskLevel, internalTags, internalNote]
          );
          await db.query(
            `INSERT INTO public.loyalty_accounts (customer_id, tier_id, points_balance, lifetime_spent_vnd)
             VALUES ($1, 'member', 0, 0) ON CONFLICT DO NOTHING`,
            [created.id]
          );
          await audit(db, req.staff, 'customer.create', 'customer', created.id, `Tạo hồ sơ khách: ${fullName}`, null, { fullName, riskLevel, internalTags }, req.branchId);
          return created;
        }

        const id = String(b.id || '').trim();
        if (!id) throw new DomainError('CUSTOMER_ID_REQUIRED', 'Thiếu mã khách hàng cần cập nhật.', 400);
        const { rows: [before] } = await db.query('SELECT * FROM public.customers WHERE id = $1 FOR UPDATE', [id]);
        if (!before) throw new DomainError('CUSTOMER_NOT_FOUND', 'Không tìm thấy hồ sơ khách hàng.', 404);

        const { rows: [after] } = await db.query(
          `UPDATE public.customers
           SET full_name = $2,
               risk_level = $3,
               internal_tags = $4,
               internal_note = $5,
               updated_at = now()
           WHERE id = $1
           RETURNING id, full_name, risk_level, internal_tags, internal_note, updated_at`,
          [id, fullName, riskLevel, internalTags, internalNote]
        );
        await audit(db, req.staff, 'customer.update', 'customer', id, `Cập nhật hồ sơ khách: ${fullName}`, { full_name: before.full_name, risk_level: before.risk_level }, after, req.branchId);
        return after;
      });
      res.json(saved);
    })
  );

  router.post(
    '/customers/adjust-points',
    requireBranch(['owner', 'branch_manager', 'cskh']),
    handler(async (req, res) => {
      requireSingleBranch(req.branchId);
      const customerId = String(req.body?.customerId || '').trim();
      const pointsDelta = Math.round(Number(req.body?.pointsDelta ?? 0));
      const reason = String(req.body?.reason || '').trim();
      if (!customerId) throw new DomainError('CUSTOMER_ID_REQUIRED', 'Thiếu mã khách hàng.', 400);
      if (!Number.isFinite(pointsDelta) || pointsDelta === 0) {
        throw new DomainError('INVALID_POINTS', 'Số điểm điều chỉnh phải khác 0.', 400);
      }
      if (reason.length < 3) {
        throw new DomainError('REASON_REQUIRED', 'Nhập lý do cộng/trừ điểm (tối thiểu 3 ký tự).', 400);
      }

      const result = await withTransaction(pool, async (db) => {
        const { rows: [cust] } = await db.query('SELECT id, full_name FROM public.customers WHERE id = $1', [customerId]);
        if (!cust) throw new DomainError('CUSTOMER_NOT_FOUND', 'Không tìm thấy khách hàng.', 404);

        await db.query(
          `INSERT INTO public.loyalty_accounts (customer_id, tier_id, points_balance, lifetime_spent_vnd)
           VALUES ($1, 'member', 0, 0) ON CONFLICT DO NOTHING`,
          [customerId]
        );

        const { rows: [acc] } = await db.query(
          'SELECT * FROM public.loyalty_accounts WHERE customer_id = $1 FOR UPDATE',
          [customerId]
        );
        const nextBalance = acc.points_balance + pointsDelta;
        if (nextBalance < 0) {
          throw new DomainError('INSUFFICIENT_POINTS', `Số dư hiện tại (${acc.points_balance} điểm) không đủ để trừ ${Math.abs(pointsDelta)} điểm.`, 409);
        }

        await db.query(
          'UPDATE public.loyalty_accounts SET points_balance = $2, updated_at = now() WHERE customer_id = $1',
          [customerId, nextBalance]
        );
        await db.query(
          `INSERT INTO public.loyalty_ledger (
             idempotency_key, customer_id, entry_type, points_delta, balance_after, reason, actor_staff_id
           ) VALUES ($1, $2, 'manual_adjust', $3, $4, $5, $6)`,
          [`manual-pts:${customerId}:${randomUUID()}`, customerId, pointsDelta, nextBalance, reason, req.staff.id]
        );

        await audit(
          db,
          req.staff,
          'loyalty.manual_adjust',
          'customer',
          customerId,
          reason,
          { points_balance: acc.points_balance },
          { points_balance: nextBalance, points_delta: pointsDelta },
          req.branchId
        );
        return { customerId, pointsBalance: nextBalance, pointsDelta };
      });
      res.json(result);
    })
  );
}

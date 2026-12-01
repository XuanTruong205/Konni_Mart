import { randomUUID } from 'node:crypto';
import { withTransaction } from './db.mjs';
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

  // 13. Promotion Upsert / Toggle (Syncs immediately to App /catalog & /checkout/quote)
  router.post(
    '/promotions/upsert',
    requireBranch(['owner', 'branch_manager', 'content_editor']),
    handler(async (req, res) => {
      requireSingleBranch(req.branchId);
      const rawCode = String(req.body?.code || '').trim().toUpperCase();
      const title = String(req.body?.title || '').trim();
      const promoType = String(req.body?.promoType || 'percent');
      if (!/^[A-Z0-9_-]{3,24}$/.test(rawCode) || !title) {
        throw new DomainError('INVALID_PROMO', 'Nhập mã khuyến mại (3–24 ký tự in hoa/số) và tên chương trình.', 400);
      }
      if (!['percent', 'fixed', 'freeship'].includes(promoType)) {
        throw new DomainError('INVALID_PROMO_TYPE', 'Loại khuyến mại không hợp lệ.', 400);
      }

      const percentOff = promoType === 'percent' ? Math.min(100, Math.max(1, Number(req.body?.percentOff || 10))) : 0;
      const fixedAmount = promoType === 'fixed' ? Math.max(1000, Number(req.body?.fixedAmountVnd || 20000)) : 0;
      const minSubtotal = Math.max(0, Number(req.body?.minSubtotalVnd || 0));
      const maxDiscount = Math.max(0, Number(req.body?.maxDiscountVnd || 50000));
      const active = req.body?.active !== false;

      const saved = await withTransaction(pool, async (db) => {
        const { rows: [row] } = await db.query(
          `INSERT INTO public.promotions (
             code, title, promo_type, percent_off, fixed_amount_vnd,
             min_subtotal_vnd, max_discount_vnd, applicable_branch_ids, active
           ) VALUES ($1, $2, $3, $4, $5, $6, $7, ARRAY[$8]::text[], $9)
           ON CONFLICT (code) DO UPDATE
           SET title = EXCLUDED.title,
               promo_type = EXCLUDED.promo_type,
               percent_off = EXCLUDED.percent_off,
               fixed_amount_vnd = EXCLUDED.fixed_amount_vnd,
               min_subtotal_vnd = EXCLUDED.min_subtotal_vnd,
               max_discount_vnd = EXCLUDED.max_discount_vnd,
               active = EXCLUDED.active,
               updated_at = now()
           RETURNING code, title, promo_type, min_subtotal_vnd, used_count,
                     CASE WHEN active THEN 'active' ELSE 'inactive' END AS status`,
          [rawCode, title, promoType, percentOff, fixedAmount, minSubtotal, maxDiscount, req.branchId, active]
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
}

import { randomUUID } from 'node:crypto';
import { withTransaction } from './db.mjs';
import {
  DomainError,
  handoverOrderStock,
  releaseOrQuarantineOrderStock,
} from './stock-ledger.mjs';
import { releaseDeliverySlot } from './delivery.mjs';

function maskPhone(raw) {
  const s = String(raw || '').trim();
  if (!s) return '—';
  const digits = s.replace(/\D/g, '');
  if (digits.length < 7) return '***';
  const prefix = s.startsWith('+') ? s.slice(0, 4) : digits.slice(0, 3);
  const suffix = digits.slice(-4);
  return `${prefix}***${suffix}`;
}

export function mountAdminOms(router, pool, requireBranch, handler, audit) {
  const omsReadRoles = [
    'owner',
    'branch_manager',
    'picker',
    'warehouse',
    'shipper',
    'cskh',
    'accountant',
  ];

  // 1. Server-side Multi-axis Order List + Fixed Tab Counts + Aggregate KPIs
  router.get(
    '/oms/orders',
    requireBranch(omsReadRoles),
    handler(async (req, res) => {
      const branchId = req.branchId;
      const dateField =
        req.query.date_field === 'promised_at'
          ? 'COALESCE(o.customer_agreed_start_at, o.created_at)'
          : 'o.created_at';

      const baseParams = [branchId];
      const baseConds = [`($1 = 'all' OR o.branch_id = $1)`];

      const fromDate = typeof req.query.from === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(req.query.from)
        ? req.query.from
        : null;
      const toDate = typeof req.query.to === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(req.query.to)
        ? req.query.to
        : null;

      if (fromDate) {
        baseParams.push(fromDate);
        baseConds.push(`(${dateField} AT TIME ZONE 'Asia/Ho_Chi_Minh')::date >= $${baseParams.length}::date`);
      }
      if (toDate) {
        baseParams.push(toDate);
        baseConds.push(`(${dateField} AT TIME ZONE 'Asia/Ho_Chi_Minh')::date <= $${baseParams.length}::date`);
      }

      const baseWhere = baseConds.join(' AND ');

      // Filter conditions (excluding `tab` first so tabCounts reflect active search/dropdown filters too, or over base date+branch)
      const filterParams = [...baseParams];
      const filterConds = [...baseConds];

      const q = typeof req.query.q === 'string' ? req.query.q.trim() : '';
      if (q) {
        const canFullPhone = Boolean(req.staff.is_owner || req.staff.can_search_customer_phone);
        const digitsOnly = q.replace(/\D/g, '');
        filterParams.push(`%${q}%`);
        const likeIdx = filterParams.length;
        const subConds = [
          `o.id ILIKE $${likeIdx}`,
          `public.unaccent_immutable(o.recipient_name) ILIKE public.unaccent_immutable($${likeIdx})`,
          `public.unaccent_immutable(o.delivery_address) ILIKE public.unaccent_immutable($${likeIdx})`,
          `COALESCE(o.promo_code, '') ILIKE $${likeIdx}`,
        ];
        if (digitsOnly.length >= 3) {
          if (canFullPhone) {
            filterParams.push(`%${digitsOnly}%`);
            subConds.push(`regexp_replace(o.recipient_phone, '\\D', '', 'g') LIKE $${filterParams.length}`);
          } else {
            filterParams.push(digitsOnly.slice(-4));
            subConds.push(`RIGHT(regexp_replace(o.recipient_phone, '\\D', '', 'g'), 4) = $${filterParams.length}`);
          }
        }
        filterConds.push(`(${subConds.join(' OR ')})`);
      }

      const fulfillmentMethod = typeof req.query.fulfillment_method === 'string' ? req.query.fulfillment_method : 'all';
      if (['delivery', 'counter_pickup'].includes(fulfillmentMethod)) {
        filterParams.push(fulfillmentMethod);
        filterConds.push(`o.fulfillment_method = $${filterParams.length}`);
      }

      const paymentMethod = typeof req.query.payment_method === 'string' ? req.query.payment_method : 'all';
      if (['cod', 'vietqr_sepay', 'zalopay', 'momo', 'counter_cash', 'counter_transfer'].includes(paymentMethod)) {
        filterParams.push(paymentMethod);
        filterConds.push(`o.payment_method = $${filterParams.length}`);
      }

      const paymentStatus = typeof req.query.payment_status === 'string' ? req.query.payment_status : 'all';
      if (paymentStatus === 'collect_more') {
        filterConds.push(`o.collect_more_due_vnd > 0 AND o.order_status <> 'cancelled'`);
      } else if (['unpaid', 'pending_online', 'paid', 'partially_paid', 'refund_pending', 'partially_refunded', 'refunded'].includes(paymentStatus)) {
        filterParams.push(paymentStatus);
        filterConds.push(`o.payment_status = $${filterParams.length}`);
      }

      const sourceChannel = typeof req.query.source_channel === 'string' ? req.query.source_channel : 'all';
      if (['zalo_mini_app', 'web'].includes(sourceChannel)) {
        filterParams.push(sourceChannel);
        filterConds.push(`o.source_channel = $${filterParams.length}`);
      }

      const issueFilter = typeof req.query.issue_filter === 'string' ? req.query.issue_filter : 'all';
      if (issueFilter === 'sla_overdue') {
        filterConds.push(
          `((o.order_status = 'pending' AND o.confirm_due_at < now()) OR (o.order_status = 'confirmed' AND o.fulfillment_status IN ('unassigned','picking','awaiting_customer') AND o.pack_due_at < now()))`
        );
      } else if (issueFilter === 'weight_variance') {
        filterConds.push(`o.final_payable_vnd <> o.agreed_payable_vnd`);
      } else if (issueFilter === 'aftersales_open') {
        filterConds.push(`o.aftersales_status <> 'none'`);
      } else if (issueFilter === 'cod_unreconciled') {
        filterConds.push(`o.cod_reconciliation_status IN ('pending_collection', 'collected_unreconciled', 'variance_open')`);
      }

      const preTabWhere = filterConds.join(' AND ');

      // Tab condition
      const tab = typeof req.query.tab === 'string' ? req.query.tab : 'all';
      const listParams = [...filterParams];
      const listConds = [...filterConds];

      const tabSqlMap = {
        pending: `o.order_status = 'pending'`,
        picking: `o.order_status = 'confirmed' AND o.fulfillment_status IN ('unassigned', 'picking')`,
        awaiting_customer: `o.order_status <> 'cancelled' AND o.fulfillment_status = 'awaiting_customer'`,
        ready_to_ship: `o.order_status = 'confirmed' AND o.fulfillment_status = 'packed'`,
        out_for_delivery: `o.order_status <> 'cancelled' AND o.fulfillment_status = 'out_for_delivery'`,
        cancel_requested: `o.order_status = 'cancel_requested'`,
        delivery_failed: `o.fulfillment_status IN ('delivery_failed', 'returned_to_branch')`,
        completed: `o.order_status = 'completed'`,
        cancelled: `o.order_status = 'cancelled'`,
      };
      if (tabSqlMap[tab]) {
        listConds.push(`(${tabSqlMap[tab]})`);
      }

      const listWhere = listConds.join(' AND ');

      const sort = typeof req.query.sort === 'string' ? req.query.sort : 'newest';
      let orderBySql = 'o.order_number DESC';
      if (sort === 'sla_urgent') {
        orderBySql = `CASE WHEN o.order_status IN ('pending','cancel_requested') THEN 0 WHEN o.order_status = 'confirmed' THEN 1 ELSE 2 END ASC, LEAST(o.confirm_due_at, o.pack_due_at) ASC, o.order_number DESC`;
      } else if (sort === 'highest_value') {
        orderBySql = 'o.final_payable_vnd DESC, o.order_number DESC';
      }

      const limit = Math.min(Math.max(Number.parseInt(String(req.query.limit || '30'), 10) || 30, 1), 200);
      const offset = Math.max(Number.parseInt(String(req.query.offset || '0'), 10) || 0, 0);

      const [tabsAndKpiRes, countRes, rowsRes, staffRes] = await Promise.all([
        pool.query(
          `SELECT
             COUNT(*)::int AS tab_all,
             COUNT(*) FILTER (WHERE o.order_status = 'pending')::int AS tab_pending,
             COUNT(*) FILTER (WHERE o.order_status = 'confirmed' AND o.fulfillment_status IN ('unassigned', 'picking'))::int AS tab_picking,
             COUNT(*) FILTER (WHERE o.order_status <> 'cancelled' AND o.fulfillment_status = 'awaiting_customer')::int AS tab_awaiting_customer,
             COUNT(*) FILTER (WHERE o.order_status = 'confirmed' AND o.fulfillment_status = 'packed')::int AS tab_ready_to_ship,
             COUNT(*) FILTER (WHERE o.order_status <> 'cancelled' AND o.fulfillment_status = 'out_for_delivery')::int AS tab_out_for_delivery,
             COUNT(*) FILTER (WHERE o.order_status = 'cancel_requested')::int AS tab_cancel_requested,
             COUNT(*) FILTER (WHERE o.fulfillment_status IN ('delivery_failed', 'returned_to_branch'))::int AS tab_delivery_failed,
             COUNT(*) FILTER (WHERE o.order_status = 'completed')::int AS tab_completed,
             COUNT(*) FILTER (WHERE o.order_status = 'cancelled')::int AS tab_cancelled,
             COUNT(*) FILTER (
               WHERE (o.order_status = 'pending' AND o.confirm_due_at < now())
                  OR (o.order_status = 'confirmed' AND o.fulfillment_status IN ('unassigned','picking','awaiting_customer') AND o.pack_due_at < now())
             )::int AS kpi_sla_overdue,
             COALESCE(SUM(o.agreed_payable_vnd) FILTER (WHERE o.order_status <> 'cancelled'), 0)::bigint AS kpi_agreed_vnd,
             COALESCE(SUM(o.final_payable_vnd) FILTER (WHERE o.order_status <> 'cancelled'), 0)::bigint AS kpi_final_vnd,
             COALESCE(SUM(o.paid_total_vnd - o.refunded_total_vnd) FILTER (WHERE o.order_status <> 'cancelled'), 0)::bigint AS kpi_net_paid_vnd,
             COALESCE(SUM(o.collect_more_due_vnd) FILTER (WHERE o.order_status <> 'cancelled'), 0)::bigint AS kpi_collect_due_vnd,
             COUNT(*) FILTER (WHERE o.cod_reconciliation_status IN ('pending_collection', 'collected_unreconciled', 'variance_open'))::int AS kpi_cod_open_count
           FROM public.orders o
           WHERE ${preTabWhere}`,
          filterParams
        ),
        pool.query(`SELECT COUNT(*)::int AS total FROM public.orders o WHERE ${listWhere}`, listParams),
        pool.query(
          `SELECT
             o.id,
             o.branch_id,
             o.source_channel,
             o.fulfillment_method,
             o.recipient_name,
             o.recipient_phone,
             o.delivery_address,
             o.delivery_note,
             dz.name AS zone_name,
             o.order_status,
             o.fulfillment_status,
             o.payment_method,
             o.payment_status,
             o.cod_reconciliation_status,
             o.aftersales_status,
             o.default_oos_action,
             o.promo_code,
             o.agreed_payable_vnd,
             o.final_payable_vnd,
             o.paid_total_vnd,
             o.refunded_total_vnd,
             o.collect_more_due_vnd,
             o.refund_due_vnd,
             o.confirm_due_at,
             o.pack_due_at,
             o.customer_agreed_start_at,
             o.customer_agreed_end_at,
             o.actual_delivered_at,
             o.issue_flags,
             o.cancel_reason,
             o.version,
             o.created_at,
             o.updated_at,
             picker.full_name AS picker_name,
             COALESCE(shipper.full_name, shp.shipper_name) AS shipper_name,
             COALESCE(item_agg.item_count, 0)::int AS item_count,
             COALESCE(item_agg.total_units, 0)::int AS total_units,
             COALESCE(item_agg.weighed_count, 0)::int AS weighed_count,
             COALESCE(item_agg.first_item_name, '') AS first_item_name
           FROM public.orders o
           LEFT JOIN public.delivery_zones dz ON dz.id = o.delivery_zone_id
           LEFT JOIN public.staff_users picker ON picker.id = o.assigned_picker_id
           LEFT JOIN public.staff_users shipper ON shipper.id = o.assigned_shipper_id
           LEFT JOIN LATERAL (
             SELECT s.shipper_name
             FROM public.delivery_shipments s
             WHERE s.order_id = o.id
             ORDER BY s.shipment_seq DESC
             LIMIT 1
           ) shp ON true
           LEFT JOIN LATERAL (
             SELECT
               COUNT(*)::int AS item_count,
               COALESCE(SUM(oi.ordered_qty), 0)::int AS total_units,
               COUNT(*) FILTER (WHERE oi.sale_mode = 'weight')::int AS weighed_count,
               (ARRAY_AGG(oi.product_name_snapshot ORDER BY oi.line_no ASC))[1] AS first_item_name
             FROM public.order_items oi
             WHERE oi.order_id = o.id
           ) item_agg ON true
           WHERE ${listWhere}
           ORDER BY ${orderBySql}
           LIMIT $${listParams.length + 1} OFFSET $${listParams.length + 2}`,
          [...listParams, limit, offset]
        ),
        branchId === 'all'
          ? Promise.resolve({ rows: [] })
          : pool.query(
              `SELECT DISTINCT u.id, u.full_name, r.role
               FROM public.staff_users u
               JOIN public.staff_branch_roles r ON r.staff_id = u.id
               WHERE r.branch_id = $1 AND u.status = 'active' AND r.role IN ('picker', 'warehouse', 'shipper', 'branch_manager')
               ORDER BY u.full_name ASC`,
              [branchId]
            ),
      ]);

      const agg = tabsAndKpiRes.rows[0] || {};
      const totalFiltered = countRes.rows[0]?.total ?? 0;

      const items = rowsRes.rows.map((row) => {
        const { recipient_phone, ...rest } = row;
        return {
          ...rest,
          recipient_phone_masked: maskPhone(recipient_phone),
        };
      });

      res.json({
        baseScopeFiltered: baseWhere !== "($1 = 'all' OR o.branch_id = $1)",
        tabCounts: {
          all: agg.tab_all ?? 0,
          pending: agg.tab_pending ?? 0,
          picking: agg.tab_picking ?? 0,
          awaiting_customer: agg.tab_awaiting_customer ?? 0,
          ready_to_ship: agg.tab_ready_to_ship ?? 0,
          out_for_delivery: agg.tab_out_for_delivery ?? 0,
          cancel_requested: agg.tab_cancel_requested ?? 0,
          delivery_failed: agg.tab_delivery_failed ?? 0,
          completed: agg.tab_completed ?? 0,
          cancelled: agg.tab_cancelled ?? 0,
        },
        kpis: {
          urgentCount:
            (agg.tab_pending ?? 0) +
            (agg.tab_cancel_requested ?? 0) +
            (agg.tab_awaiting_customer ?? 0),
          slaOverdueCount: agg.kpi_sla_overdue ?? 0,
          activeOpsCount:
            (agg.tab_picking ?? 0) +
            (agg.tab_ready_to_ship ?? 0) +
            (agg.tab_out_for_delivery ?? 0),
          pickingCount: agg.tab_picking ?? 0,
          readyCount: agg.tab_ready_to_ship ?? 0,
          shippingCount: agg.tab_out_for_delivery ?? 0,
          agreedTotalVnd: Number(agg.kpi_agreed_vnd ?? 0),
          finalTotalVnd: Number(agg.kpi_final_vnd ?? 0),
          netPaidTotalVnd: Number(agg.kpi_net_paid_vnd ?? 0),
          collectMoreDueVnd: Number(agg.kpi_collect_due_vnd ?? 0),
          codOpenCount: agg.kpi_cod_open_count ?? 0,
        },
        staffOptions: staffRes.rows,
        items,
        totalFiltered,
        nextOffset: offset + items.length < totalFiltered ? offset + limit : null,
      });
    })
  );

  // 2. Full 360° Order Dossier for Slide-Over Drawer & Printable Slip (Single Round-Trip JSON Aggregation)
  router.get(
    '/oms/orders/:id',
    requireBranch(omsReadRoles),
    handler(async (req, res) => {
      const orderId = req.params.id;
      const { rows: [orderRow] } = await pool.query(
        `SELECT
           o.*,
           b.name AS branch_name,
           b.address AS branch_address,
           b.support_phone AS branch_hotline,
           dz.name AS zone_name,
           picker.full_name AS picker_name,
           shipper.full_name AS shipper_name,
           COALESCE((
             SELECT json_agg(row_to_json(it_q) ORDER BY it_q.line_no ASC)
             FROM (
               SELECT
                 oi.*,
                 COALESCE((
                   SELECT json_agg(json_build_object(
                     'picked_qty', p.picked_qty,
                     'picked_grams', p.picked_grams,
                     'picked_at', p.picked_at,
                     'batch_code', ib.batch_code,
                     'expires_at', ib.expires_at
                   ) ORDER BY p.picked_at ASC)
                   FROM public.order_item_picks p
                   LEFT JOIN public.inventory_batches ib ON ib.id = p.batch_id
                   WHERE p.order_item_id = oi.id
                 ), '[]'::json) AS picks
               FROM public.order_items oi
               WHERE oi.order_id = o.id
             ) it_q
           ), '[]'::json) AS agg_items,
           COALESCE((
             SELECT json_agg(h ORDER BY h.id DESC)
             FROM public.order_status_history h WHERE h.order_id = o.id
           ), '[]'::json) AS agg_history,
           COALESCE((
             SELECT json_agg(c ORDER BY c.created_at DESC)
             FROM public.order_customer_confirmations c WHERE c.order_id = o.id
           ), '[]'::json) AS agg_confirmations,
           COALESCE((
             SELECT json_agg(cr ORDER BY cr.created_at DESC)
             FROM public.order_cancel_requests cr WHERE cr.order_id = o.id
           ), '[]'::json) AS agg_cancels,
           COALESCE((
             SELECT json_agg(s ORDER BY s.shipment_seq DESC)
             FROM public.delivery_shipments s WHERE s.order_id = o.id
           ), '[]'::json) AS agg_shipments,
           COALESCE((
             SELECT json_agg(pt ORDER BY pt.created_at DESC)
             FROM public.payment_transactions pt WHERE pt.order_id = o.id
           ), '[]'::json) AS agg_payments,
           COALESCE((
             SELECT json_agg(json_build_object('id', t.id, 'category', t.category, 'priority', t.priority, 'status', t.status, 'subject', t.subject, 'created_at', t.created_at) ORDER BY t.created_at DESC)
             FROM public.support_tickets t WHERE t.order_id = o.id
           ), '[]'::json) AS agg_tickets,
           COALESCE((
             SELECT json_agg(json_build_object('id', r.id, 'return_type', r.return_type, 'reason_category', r.reason_category, 'approved_refund_vnd', r.approved_refund_vnd, 'status', r.status, 'created_at', r.created_at) ORDER BY r.created_at DESC)
             FROM public.order_returns r WHERE r.order_id = o.id
           ), '[]'::json) AS agg_returns
         FROM public.orders o
         JOIN public.branches b ON b.id = o.branch_id
         LEFT JOIN public.delivery_zones dz ON dz.id = o.delivery_zone_id
         LEFT JOIN public.staff_users picker ON picker.id = o.assigned_picker_id
         LEFT JOIN public.staff_users shipper ON shipper.id = o.assigned_shipper_id
         WHERE o.id = $1 AND ($2 = 'all' OR o.branch_id = $2)`,
        [orderId, req.branchId]
      );
      if (!orderRow) {
        throw new DomainError('ORDER_NOT_FOUND', 'Không tìm thấy đơn hàng trong phạm vi chi nhánh đang chọn.', 404);
      }

      const {
        recipient_phone,
        initial_recipient_snapshot,
        current_recipient_snapshot,
        agg_items,
        agg_history,
        agg_confirmations,
        agg_cancels,
        agg_shipments,
        agg_payments,
        agg_tickets,
        agg_returns,
        ...safeOrder
      } = orderRow;

      res.json({
        order: {
          ...safeOrder,
          recipient_phone_masked: maskPhone(recipient_phone),
          can_reveal_phone: Boolean(req.staff.is_owner || req.staff.can_search_customer_phone),
        },
        items: agg_items || [],
        history: agg_history || [],
        confirmations: agg_confirmations || [],
        cancelRequests: agg_cancels || [],
        shipments: agg_shipments || [],
        payments: agg_payments || [],
        tickets: agg_tickets || [],
        returns: agg_returns || [],
      });
    })
  );

  // 3. Audited PII Recipient Phone Reveal
  router.post(
    '/oms/orders/:id/reveal-phone',
    requireBranch(['owner', 'branch_manager', 'cskh', 'shipper']),
    handler(async (req, res) => {
      const isShipperAssigned = !req.staff.is_owner && !req.staff.can_search_customer_phone;
      const reason = String(req.body?.reason || '').trim();
      if (reason.length < 5 || reason.length > 250) {
        throw new DomainError('REASON_REQUIRED', 'Vui lòng nhập lý do nghiệp vụ (tối thiểu 5 ký tự) để ghi nhật ký kiểm toán PII.', 400);
      }

      const phone = await withTransaction(pool, async (db) => {
        const { rows: [order] } = await db.query(
          `SELECT id, branch_id, recipient_phone, assigned_shipper_id, fulfillment_status
           FROM public.orders
           WHERE id = $1 AND ($2 = 'all' OR branch_id = $2)`,
          [req.params.id, req.branchId]
        );
        if (!order) throw new DomainError('ORDER_NOT_FOUND', 'Không tìm thấy đơn hàng.', 404);

        if (isShipperAssigned) {
          if (order.assigned_shipper_id !== req.staff.id || order.fulfillment_status !== 'out_for_delivery') {
            throw new DomainError('FORBIDDEN_PII', 'Tài khoản của bạn chưa được cấp quyền mở khóa SĐT toàn cục.', 403);
          }
        }

        await audit(
          db,
          req.staff,
          'order.reveal_recipient_phone',
          'order',
          order.id,
          reason,
          null,
          { revealed: true },
          order.branch_id
        );
        return order.recipient_phone;
      });

      res.json({ recipientPhone: phone });
    })
  );

  // 4. Weigh Item / Update Fulfilled Grams or Shortage in Drawer
  router.post(
    '/oms/orders/:id/weigh-item',
    requireBranch(['owner', 'branch_manager', 'picker', 'warehouse']),
    handler(async (req, res) => {
      if (!req.branchId || req.branchId === 'all') {
        throw new DomainError('SELECT_BRANCH', 'Chọn chi nhánh cụ thể để cập nhật cân ký.', 400);
      }
      const { orderItemId, actualGrams, fulfilledQty, note = '' } = req.body ?? {};
      if (!orderItemId) throw new DomainError('ITEM_REQUIRED', 'Thiếu mã dòng sản phẩm.', 400);

      const result = await withTransaction(pool, async (db) => {
        const { rows: [order] } = await db.query(
          'SELECT * FROM public.orders WHERE id = $1 AND branch_id = $2 FOR UPDATE',
          [req.params.id, req.branchId]
        );
        if (!order) throw new DomainError('ORDER_NOT_FOUND', 'Không tìm thấy đơn hàng.', 404);
        if (!['pending', 'confirmed'].includes(order.order_status) || ['packed', 'out_for_delivery', 'delivered'].includes(order.fulfillment_status)) {
          throw new DomainError('INVALID_STAGE', 'Chỉ được điều chỉnh cân ký/số lượng trước khi niêm phong đóng gói.', 409);
        }

        const { rows: [item] } = await db.query(
          'SELECT * FROM public.order_items WHERE id = $1 AND order_id = $2 FOR UPDATE',
          [orderItemId, order.id]
        );
        if (!item) throw new DomainError('ITEM_NOT_FOUND', 'Không tìm thấy dòng hàng.', 404);

        if (item.sale_mode === 'weight') {
          const grams = Number(actualGrams);
          if (!Number.isInteger(grams) || grams < 0 || grams > 50000) {
            throw new DomainError('INVALID_GRAMS', 'Nhập số gram thực cân hợp lệ.', 400);
          }
          const orderedGrams = item.ordered_grams || 1000;
          const newLineVnd = Math.round(((item.agreed_price_per_kg_vnd || 0) * grams) / 1000);
          const deltaVnd = newLineVnd - item.agreed_line_total_vnd;
          const underweightPct = orderedGrams > 0 ? ((orderedGrams - grams) / orderedGrams) * 100 : 0;

          const exceedsUnderweight = underweightPct > Number(order.allow_underweight_pct || 5);
          const exceedsOverageCap = deltaVnd > Number(order.order_overage_cap_vnd || 10000);

          if ((exceedsUnderweight || exceedsOverageCap) && grams > 0) {
            // Requires customer confirmation on App!
            const proposedPayable = Math.max(order.final_payable_vnd - item.fulfilled_line_total_vnd + newLineVnd, 0);
            await db.query(
              `UPDATE public.order_items
               SET shortage_resolution = 'pending_resolution', line_status = 'awaiting_customer'
               WHERE id = $1`,
              [item.id]
            );
            await db.query(
              `INSERT INTO public.order_customer_confirmations (
                 order_id, order_item_id, confirmation_type, proposal_payload,
                 previous_payable_vnd, proposed_payable_vnd, fallback_action,
                 status, expires_at, created_by
               ) VALUES ($1, $2, 'weight_variance', $3::jsonb, $4, $5, $6, 'pending', now() + interval '10 minutes', $7)`,
              [
                order.id,
                item.id,
                JSON.stringify({ actualGrams: grams, orderedGrams, productName: item.product_name_snapshot, note }),
                order.final_payable_vnd,
                proposedPayable,
                order.default_oos_action || 'remove_item',
                req.staff.id,
              ]
            );
            await db.query(
              `UPDATE public.orders
               SET order_status = 'confirmed',
                   fulfillment_status = 'awaiting_customer',
                   confirmed_at = COALESCE(confirmed_at, now()),
                   version = version + 1,
                   updated_at = now()
               WHERE id = $1`,
              [order.id]
            );
            await audit(db, req.staff, 'order.weigh_exceeds_tolerance', 'order', order.id, 'Lệch cân ký vượt ngưỡng — gửi khách xác nhận', null, { grams, orderedGrams }, req.branchId);
            return { mode: 'awaiting_customer', message: 'Khối lượng lệch vượt ngưỡng dung sai — đã gửi đề xuất sang App khách hàng.' };
          }

          // Auto-adjust within tolerance!
          const nextQty = grams === 0 ? 0 : item.ordered_qty;
          await db.query(
            `UPDATE public.order_items
             SET fulfilled_grams = $1,
                 fulfilled_qty = $2,
                 fulfilled_line_total_vnd = $3,
                 net_customer_paid_line_vnd = GREATEST($3 - allocated_discount_vnd, 0),
                 shortage_resolution = CASE WHEN $1 = 0 THEN 'removed' ELSE 'weight_adjusted_auto' END,
                 line_status = CASE WHEN $1 = 0 THEN 'removed' ELSE 'picked_full' END
             WHERE id = $4`,
            [grams, nextQty, newLineVnd, item.id]
          );
        } else {
          const qty = Number(fulfilledQty);
          if (!Number.isInteger(qty) || qty < 0 || qty > item.ordered_qty) {
            throw new DomainError('INVALID_QTY', `Số lượng thực nhặt phải từ 0 đến ${item.ordered_qty}.`, 400);
          }
          const newLineVnd = qty * item.agreed_unit_price_vnd;
          const shortage = item.ordered_qty - qty;
          if (shortage > 0 && (item.is_must_have || order.default_oos_action === 'ask_me')) {
            const proposedPayable = Math.max(order.final_payable_vnd - item.fulfilled_line_total_vnd + newLineVnd, 0);
            await db.query(
              `UPDATE public.order_items
               SET shortage_qty = $1, shortage_resolution = 'pending_resolution', line_status = 'awaiting_customer'
               WHERE id = $2`,
              [shortage, item.id]
            );
            await db.query(
              `INSERT INTO public.order_customer_confirmations (
                 order_id, order_item_id, confirmation_type, proposal_payload,
                 previous_payable_vnd, proposed_payable_vnd, fallback_action,
                 status, expires_at, created_by
               ) VALUES ($1, $2, 'substitution', $3::jsonb, $4, $5, $6, 'pending', now() + interval '10 minutes', $7)`,
              [
                order.id,
                item.id,
                JSON.stringify({ proposedQty: qty, orderedQty: item.ordered_qty, productName: item.product_name_snapshot, note }),
                order.final_payable_vnd,
                proposedPayable,
                order.default_oos_action || 'remove_item',
                req.staff.id,
              ]
            );
            await db.query(
              `UPDATE public.orders
               SET order_status = 'confirmed',
                   fulfillment_status = 'awaiting_customer',
                   confirmed_at = COALESCE(confirmed_at, now()),
                   version = version + 1,
                   updated_at = now()
               WHERE id = $1`,
              [order.id]
            );
            return { mode: 'awaiting_customer', message: 'Món thiếu cần khách xác nhận — đã gửi thông báo sang App khách hàng.' };
          }

          await db.query(
            `UPDATE public.order_items
             SET fulfilled_qty = $1,
                 shortage_qty = $2,
                 fulfilled_line_total_vnd = $3,
                 net_customer_paid_line_vnd = GREATEST($3 - allocated_discount_vnd, 0),
                 shortage_resolution = CASE WHEN $1 = 0 THEN 'removed' WHEN $2 > 0 THEN 'removed' ELSE 'found_full' END,
                 line_status = CASE WHEN $1 = 0 THEN 'removed' WHEN $2 > 0 THEN 'picked_partial' ELSE 'picked_full' END
             WHERE id = $4`,
            [qty, shortage, newLineVnd, item.id]
          );
        }

        // Recompute Truth 2 totals on order
        const { rows: [sumRow] } = await db.query(
          `SELECT COALESCE(SUM(fulfilled_line_total_vnd), 0)::int AS fulfilled_sub
           FROM public.order_items WHERE order_id = $1`,
          [order.id]
        );
        const fulfilledSub = sumRow.fulfilled_sub;
        const finalDiscount = Math.min(order.agreed_discount_vnd, fulfilledSub);
        const finalPtsDiscount = Math.min(order.agreed_points_discount_vnd, Math.max(fulfilledSub - finalDiscount, 0));
        const finalShip = fulfilledSub === 0 ? 0 : order.agreed_shipping_vnd;
        const finalPayable = Math.max(fulfilledSub - finalDiscount - finalPtsDiscount + finalShip, 0);

        await db.query(
          `UPDATE public.orders
           SET order_status = CASE WHEN order_status = 'pending' THEN 'confirmed' ELSE order_status END,
               fulfillment_status = CASE WHEN fulfillment_status = 'unassigned' THEN 'picking' ELSE fulfillment_status END,
               assigned_picker_id = COALESCE(assigned_picker_id, $1),
               confirmed_at = COALESCE(confirmed_at, now()),
               fulfilled_subtotal_vnd = $2,
               final_discount_vnd = $3,
               final_points_discount_vnd = $4,
               final_shipping_vnd = $5,
               final_payable_vnd = $6,
               version = version + 1,
               updated_at = now()
           WHERE id = $7`,
          [req.staff.id, fulfilledSub, finalDiscount, finalPtsDiscount, finalShip, finalPayable, order.id]
        );

        await audit(db, req.staff, 'order.weigh_item', 'order', order.id, 'Cập nhật thực cân / thực nhặt dòng hàng', null, { orderItemId, fulfilledSub, finalPayable }, req.branchId);
        return { mode: 'auto_updated', finalPayableVnd: finalPayable, message: 'Đã cập nhật khối lượng/số lượng thực giao và tính lại tổng phải thu.' };
      });

      res.json(result);
    })
  );

  // 5. Handle Customer Cancel Request (Approve Cancel & Release Stock OR Reject & Continue)
  router.post(
    '/oms/orders/:id/handle-cancel-request',
    requireBranch(['owner', 'branch_manager', 'cskh']),
    handler(async (req, res) => {
      if (!req.branchId || req.branchId === 'all') {
        throw new DomainError('SELECT_BRANCH', 'Chọn chi nhánh cụ thể để xử lý yêu cầu hủy.', 400);
      }
      const decision = req.body?.decision;
      const note = String(req.body?.note || '').trim() || 'Cửa hàng đã xử lý yêu cầu hủy đơn';
      if (!['approve', 'reject'].includes(decision)) {
        throw new DomainError('INVALID_DECISION', 'Chọn Chấp thuận hủy hoặc Từ chối.', 400);
      }

      const result = await withTransaction(pool, async (db) => {
        const { rows: [before] } = await db.query(
          'SELECT * FROM public.orders WHERE id = $1 AND branch_id = $2 FOR UPDATE',
          [req.params.id, req.branchId]
        );
        if (!before) throw new DomainError('ORDER_NOT_FOUND', 'Không tìm thấy đơn hàng.', 404);

        if (decision === 'reject') {
          const { rows: [after] } = await db.query(
            `UPDATE public.orders
             SET order_status = 'confirmed',
                 version = version + 1,
                 updated_at = now()
             WHERE id = $1
             RETURNING id, order_status, fulfillment_status, version`,
            [before.id]
          );
          await db.query(
            `UPDATE public.order_cancel_requests
             SET status = 'rejected_continue', handled_by = $1, resolution_note = $2, resolved_at = now()
             WHERE order_id = $3 AND status = 'pending_shift_lead'`,
            [req.staff.id, note, before.id]
          );
          await db.query(
            `INSERT INTO public.order_status_history (
               order_id, from_order_status, to_order_status,
               from_fulfillment_status, to_fulfillment_status,
               actor_type, actor_staff_id, actor_label, reason
             ) VALUES ($1, $2, 'confirmed', $3, $3, 'staff', $4, $5, $6)`,
            [before.id, before.order_status, before.fulfillment_status, req.staff.id, req.staff.full_name, note]
          );
          await audit(db, req.staff, 'order.reject_cancel_request', 'order', before.id, note, { order_status: before.order_status }, after, req.branchId);
          return after;
        }

        // Approve cancel -> release reserved stock & delivery slot
        const { rows: items } = await db.query(
          'SELECT * FROM public.order_items WHERE order_id = $1 ORDER BY line_no ASC FOR UPDATE',
          [before.id]
        );
        const heldLines = items
          .filter((i) => i.reserved_qty_held > 0)
          .map((i) => ({
            productId: i.product_id,
            qty: i.reserved_qty_held,
            disposition: ['chilled', 'frozen'].includes(i.storage_mode) && before.fulfillment_status === 'packed' ? 'quarantine' : 'restock',
          }));

        if (heldLines.length > 0) {
          await releaseOrQuarantineOrderStock(db, {
            branchId: req.branchId,
            lines: heldLines,
            orderId: before.id,
            referenceId: `CANCELREQ-${before.id}`,
            actorStaffId: req.staff.id,
            actorLabel: req.staff.email,
          });
          await db.query('UPDATE public.order_items SET reserved_qty_held = 0, line_status = \'removed\' WHERE order_id = $1', [before.id]);
        }
        if (before.slot_capacity_id) {
          await releaseDeliverySlot(db, before.slot_capacity_id);
        }

        const nextPayStatus = before.paid_total_vnd > before.refunded_total_vnd ? 'refund_pending' : before.payment_status;
        const { rows: [after] } = await db.query(
          `UPDATE public.orders
           SET order_status = 'cancelled',
               payment_status = $1,
               cancel_reason = $2,
               cancelled_by_type = 'customer',
               cancelled_at = now(),
               slot_capacity_id = NULL,
               version = version + 1,
               updated_at = now()
           WHERE id = $3
           RETURNING id, order_status, fulfillment_status, payment_status, version`,
          [nextPayStatus, note, before.id]
        );
        await db.query(
          `UPDATE public.order_cancel_requests
           SET status = 'approved_cancelled', handled_by = $1, resolution_note = $2, resolved_at = now()
           WHERE order_id = $3 AND status = 'pending_shift_lead'`,
          [req.staff.id, note, before.id]
        );
        await db.query(
          `INSERT INTO public.order_status_history (
             order_id, from_order_status, to_order_status,
             from_fulfillment_status, to_fulfillment_status,
             actor_type, actor_staff_id, actor_label, reason
           ) VALUES ($1, $2, 'cancelled', $3, $3, 'staff', $4, $5, $6)`,
          [before.id, before.order_status, before.fulfillment_status, req.staff.id, req.staff.full_name, note]
        );
        await audit(db, req.staff, 'order.approve_cancel_request', 'order', before.id, note, { order_status: before.order_status }, after, req.branchId);
        return after;
      });

      res.json(result);
    })
  );

  // 6. Mark Delivery Failed Attempt
  router.post(
    '/oms/orders/:id/delivery-failed',
    requireBranch(['owner', 'branch_manager', 'shipper', 'warehouse', 'cskh']),
    handler(async (req, res) => {
      if (!req.branchId || req.branchId === 'all') {
        throw new DomainError('SELECT_BRANCH', 'Chọn chi nhánh cụ thể để cập nhật kết quả giao.', 400);
      }
      const outcome = ['no_answer', 'customer_refused', 'wrong_address', 'damaged_in_transit', 'rescheduled'].includes(req.body?.outcome)
        ? req.body.outcome
        : 'no_answer';
      const note = String(req.body?.note || 'Khách chưa nghe máy / hẹn giao lại').trim();

      const updated = await withTransaction(pool, async (db) => {
        const { rows: [before] } = await db.query(
          'SELECT * FROM public.orders WHERE id = $1 AND branch_id = $2 FOR UPDATE',
          [req.params.id, req.branchId]
        );
        if (!before) throw new DomainError('ORDER_NOT_FOUND', 'Không tìm thấy đơn hàng.', 404);
        if (before.fulfillment_status !== 'out_for_delivery') {
          throw new DomainError('INVALID_STAGE', 'Chỉ ghi nhận giao thất bại khi đơn đang trên đường giao.', 409);
        }

        const { rows: [shp] } = await db.query(
          'SELECT * FROM public.delivery_shipments WHERE order_id = $1 ORDER BY shipment_seq DESC LIMIT 1 FOR UPDATE',
          [before.id]
        );
        if (shp) {
          await db.query(`UPDATE public.delivery_shipments SET status = 'failed', completed_at = now() WHERE id = $1`, [shp.id]);
          const { rows: [cnt] } = await db.query('SELECT COUNT(*)::int AS c FROM public.delivery_attempts WHERE shipment_id = $1', [shp.id]);
          await db.query(
            `INSERT INTO public.delivery_attempts (shipment_id, attempt_no, event_idempotency_key, outcome, note, recorded_by)
             VALUES ($1, $2, $3, $4, $5, $6)`,
            [shp.id, (cnt?.c ?? 0) + 1, `fail:${shp.id}:${randomUUID()}`, outcome, note, req.staff.id]
          );
        }

        const { rows: [after] } = await db.query(
          `UPDATE public.orders
           SET fulfillment_status = 'delivery_failed',
               issue_flags = ARRAY(SELECT DISTINCT unnest(array_append(issue_flags, 'delivery_failed'))),
               version = version + 1,
               updated_at = now()
           WHERE id = $1
           RETURNING id, order_status, fulfillment_status, version`,
          [before.id]
        );
        await db.query(
          `INSERT INTO public.order_status_history (
             order_id, from_order_status, to_order_status,
             from_fulfillment_status, to_fulfillment_status,
             actor_type, actor_staff_id, actor_label, reason
           ) VALUES ($1, $2, $2, 'out_for_delivery', 'delivery_failed', 'staff', $3, $4, $5)`,
          [before.id, before.order_status, req.staff.id, req.staff.full_name, `Giao chưa thành công (${outcome}): ${note}`]
        );
        await audit(db, req.staff, 'order.delivery_failed', 'order', before.id, note, { fulfillment_status: 'out_for_delivery' }, after, req.branchId);
        return after;
      });

      res.json(updated);
    })
  );

  // 7. Bulk Wave Operations (Bulk Claim, Bulk Start Picking, Bulk Assign Shipper & Dispatch)
  router.post(
    '/oms/orders/bulk-action',
    requireBranch(['owner', 'branch_manager', 'picker', 'warehouse']),
    handler(async (req, res) => {
      if (!req.branchId || req.branchId === 'all') {
        throw new DomainError('SELECT_BRANCH', 'Vui lòng chọn một chi nhánh cụ thể trước khi thao tác hàng loạt.', 400);
      }
      const { action, orderIds, shipperStaffId, shipperName, shipperPhone } = req.body ?? {};
      if (!['claim', 'start_picking', 'dispatch'].includes(action)) {
        throw new DomainError('INVALID_BULK_ACTION', 'Thao tác hàng loạt không hợp lệ.', 400);
      }
      if (!Array.isArray(orderIds) || orderIds.length === 0 || orderIds.length > 50) {
        throw new DomainError('INVALID_ORDER_IDS', 'Chọn từ 1 đến 50 đơn hàng để thực hiện.', 400);
      }

      const succeeded = [];
      const skipped = [];

      for (const rawId of orderIds) {
        const id = String(rawId);
        try {
          await withTransaction(pool, async (db) => {
            const { rows: [before] } = await db.query(
              'SELECT * FROM public.orders WHERE id = $1 AND branch_id = $2 FOR UPDATE',
              [id, req.branchId]
            );
            if (!before) {
              skipped.push({ id, reason: 'Không tìm thấy đơn' });
              return;
            }

            if (action === 'claim') {
              if (before.order_status !== 'pending') {
                skipped.push({ id, reason: 'Đơn không còn ở trạng thái Chờ xác nhận' });
                return;
              }
              await db.query(
                `UPDATE public.orders
                 SET order_status = 'confirmed', confirmed_at = now(), version = version + 1, updated_at = now()
                 WHERE id = $1`,
                [id]
              );
              await db.query(
                `INSERT INTO public.order_status_history (
                   order_id, from_order_status, to_order_status, from_fulfillment_status, to_fulfillment_status,
                   actor_type, actor_staff_id, actor_label, reason
                 ) VALUES ($1, 'pending', 'confirmed', $2, $2, 'staff', $3, $4, 'Nhận đơn hàng loạt')`,
                [id, before.fulfillment_status, req.staff.id, req.staff.full_name]
              );
              await audit(db, req.staff, 'order.bulk_claim', 'order', id, 'Nhận đơn hàng loạt', null, { order_status: 'confirmed' }, req.branchId);
              succeeded.push(id);
            } else if (action === 'start_picking') {
              if (!['pending', 'confirmed'].includes(before.order_status) || before.fulfillment_status !== 'unassigned') {
                skipped.push({ id, reason: 'Đơn đã được phân công soạn hoặc đã đóng gói' });
                return;
              }
              const nextOrd = before.order_status === 'pending' ? 'confirmed' : before.order_status;
              await db.query(
                `UPDATE public.orders
                 SET order_status = $1, fulfillment_status = 'picking', assigned_picker_id = $2,
                     confirmed_at = COALESCE(confirmed_at, now()), version = version + 1, updated_at = now()
                 WHERE id = $3`,
                [nextOrd, req.staff.id, id]
              );
              await db.query(
                `INSERT INTO public.order_status_history (
                   order_id, from_order_status, to_order_status, from_fulfillment_status, to_fulfillment_status,
                   actor_type, actor_staff_id, actor_label, reason
                 ) VALUES ($1, $2, $3, 'unassigned', 'picking', 'staff', $4, $5, 'Bắt đầu soạn gộp (Wave Picking)')`,
                [id, before.order_status, nextOrd, req.staff.id, req.staff.full_name]
              );
              await audit(db, req.staff, 'order.bulk_start_picking', 'order', id, 'Soạn hàng gộp', null, { fulfillment_status: 'picking' }, req.branchId);
              succeeded.push(id);
            } else if (action === 'dispatch') {
              if (before.order_status !== 'confirmed' || before.fulfillment_status !== 'packed') {
                skipped.push({ id, reason: 'Chỉ xuất giao gộp các đơn Đã đóng gói' });
                return;
              }
              const { rows: items } = await db.query(
                'SELECT * FROM public.order_items WHERE order_id = $1 ORDER BY line_no ASC FOR UPDATE',
                [id]
              );
              const shipmentId = `SHP-${id}-1`;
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
                  orderId: id,
                  referenceId: shipmentId,
                  actorStaffId: req.staff.id,
                  actorLabel: req.staff.email,
                });
                await db.query('UPDATE public.order_items SET reserved_qty_held = 0 WHERE order_id = $1', [id]);
              }
              const codExpected = before.payment_status === 'paid' ? 0 : before.final_payable_vnd;
              const sName = String(shipperName || req.staff.full_name || 'Shipper Konni Mart').trim();
              const sPhone = String(shipperPhone || '0909888777').trim();
              await db.query(
                `INSERT INTO public.delivery_shipments (
                   id, order_id, shipment_seq, shipment_type, shipper_staff_id,
                   shipper_name, shipper_phone, ambient_bags, chilled_bags, frozen_bags,
                   cod_expected_vnd, status, handed_over_at
                 ) VALUES ($1, $2, 1, 'primary', $3, $4, $5, 1, 0, 0, $6, 'out_for_delivery', now())
                 ON CONFLICT (order_id, shipment_seq) DO UPDATE
                 SET status = 'out_for_delivery', shipper_name = EXCLUDED.shipper_name, handed_over_at = now()`,
                [shipmentId, id, shipperStaffId || req.staff.id, sName, sPhone, codExpected]
              );
              await db.query(
                `UPDATE public.orders
                 SET fulfillment_status = 'out_for_delivery',
                     assigned_shipper_id = COALESCE($1, assigned_shipper_id),
                     cod_reconciliation_status = CASE WHEN $2 > 0 THEN 'pending_collection' ELSE cod_reconciliation_status END,
                     version = version + 1,
                     updated_at = now()
                 WHERE id = $3`,
                [shipperStaffId || null, codExpected, id]
              );
              await db.query(
                `INSERT INTO public.order_status_history (
                   order_id, from_order_status, to_order_status, from_fulfillment_status, to_fulfillment_status,
                   actor_type, actor_staff_id, actor_label, reason
                 ) VALUES ($1, $2, $2, 'packed', 'out_for_delivery', 'staff', $3, $4, $5)`,
                [id, before.order_status, req.staff.id, req.staff.full_name, `Xuất giao tuyến gộp cho ${sName}`]
              );
              await audit(db, req.staff, 'order.bulk_dispatch', 'order', id, `Xuất giao gộp (${sName})`, null, { fulfillment_status: 'out_for_delivery' }, req.branchId);
              succeeded.push(id);
            }
          });
        } catch (err) {
          skipped.push({ id, reason: err?.message || 'Lỗi xử lý đơn' });
        }
      }

      res.json({ succeeded, skipped });
    })
  );
}

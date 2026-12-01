const resources = [
  ['customers', ['cskh'], 'SELECT c.id,c.full_name,count(*) AS order_count,max(o.created_at) AS last_order FROM public.customers c JOIN public.orders o ON o.buyer_customer_id=c.id WHERE o.branch_id=$1 GROUP BY c.id,c.full_name ORDER BY last_order DESC,c.id'],
  ['batches', ['warehouse'], 'SELECT batch_code,product_id,remaining_qty,expires_at,status FROM public.inventory_batches WHERE branch_id=$1 ORDER BY expires_at,id'],
  ['documents', ['warehouse'], 'SELECT id,doc_type,status,created_at FROM public.inventory_documents WHERE branch_id=$1 ORDER BY created_at DESC,id'],
  ['suppliers', ['warehouse'], 'SELECT s.id,s.name,s.payment_terms FROM public.suppliers s WHERE EXISTS (SELECT 1 FROM public.purchase_orders p WHERE p.supplier_id=s.id AND p.branch_id=$1) OR EXISTS (SELECT 1 FROM public.inventory_batches b WHERE b.supplier_id=s.id AND b.branch_id=$1) ORDER BY s.name,s.id'],
  ['payments', ['accountant'], 'SELECT id,order_id,provider,amount_vnd,status,paid_at FROM public.payment_transactions WHERE branch_id=$1 ORDER BY created_at DESC,id'],
  ['refunds', ['accountant'], 'SELECT id,order_id,payout_method,amount_vnd,status FROM public.refund_payouts WHERE branch_id=$1 ORDER BY id'],
  ['reviews', ['cskh'], 'SELECT r.id,r.product_id,r.rating,r.comment,r.status FROM public.product_reviews r JOIN public.orders o ON o.id=r.order_id WHERE o.branch_id=$1 ORDER BY r.created_at DESC,r.id'],
  ['logs', [], 'SELECT id,actor_label,action,target_type,created_at FROM public.audit_logs WHERE branch_id=$1 OR branch_id IS NULL ORDER BY id DESC'],
  ['orders', ['picker', 'cskh', 'accountant'], 'SELECT id, order_status, fulfillment_status, payment_status, agreed_payable_vnd, created_at, version FROM public.orders WHERE branch_id=$1 ORDER BY order_number DESC'],
  ['shipments', ['warehouse', 'shipper'], 'SELECT s.id,s.order_id,s.shipment_type,s.cod_expected_vnd FROM public.delivery_shipments s JOIN public.orders o ON o.id=s.order_id WHERE o.branch_id=$1 ORDER BY s.id DESC'],
  ['promotions', ['content_editor'], 'SELECT code,title,promo_type,min_subtotal_vnd,used_count,CASE WHEN active THEN \'active\' ELSE \'inactive\' END AS status FROM public.promotions WHERE applicable_branch_ids IS NULL OR $1=ANY(applicable_branch_ids) ORDER BY code'],
  ['tickets', ['cskh'], 'SELECT id,order_id,category,priority,status FROM public.support_tickets WHERE branch_id=$1 ORDER BY created_at DESC,id'],
  ['reconciliations', ['accountant'], 'SELECT id,shipper_name,status,expected_total_vnd,handed_over_total_vnd,variance_vnd FROM public.cod_reconciliations WHERE branch_id=$1 ORDER BY created_at DESC,id'],
  ['cms', ['content_editor'], 'SELECT id,title_note,status,published_at FROM public.cms_revisions WHERE branch_id=$1 OR branch_id IS NULL ORDER BY id DESC'],
  ['staff', [], 'SELECT u.full_name,u.email,u.status,r.role,CASE WHEN u.can_search_customer_phone THEN \'allowed\' ELSE \'restricted\' END AS phone_lookup,u.id FROM public.staff_users u JOIN public.staff_branch_roles r ON r.staff_id=u.id WHERE r.branch_id=$1 ORDER BY u.full_name,u.id,r.role'],

  // Expanded Enterprise Retail Operational Views
  ['sla-queue', ['picker', 'cskh', 'warehouse'], 'SELECT id, order_status, fulfillment_status, payment_method, agreed_payable_vnd, created_at, version FROM public.orders WHERE branch_id=$1 AND (order_status IN (\'pending\',\'cancel_requested\') OR fulfillment_status=\'awaiting_customer\') ORDER BY created_at ASC'],
  ['pos-orders', ['cashier', 'accountant', 'cskh'], 'SELECT id, order_status, payment_method, payment_status, agreed_payable_vnd, created_at FROM public.orders WHERE branch_id=$1 AND source_channel=\'counter_pos\' ORDER BY order_number DESC'],
  ['picking-queue', ['picker', 'warehouse', 'cskh'], 'SELECT id, order_status, fulfillment_status, default_oos_action, agreed_payable_vnd, created_at, version FROM public.orders WHERE branch_id=$1 AND order_status NOT IN (\'cancelled\',\'completed\') AND fulfillment_status IN (\'unassigned\',\'pending\',\'picking\',\'awaiting_customer\',\'packed\') ORDER BY order_number DESC'],
  ['categories-list', ['warehouse', 'content_editor'], 'SELECT c.id, c.name, c.fresh_claim_window_hours, count(p.id)::int AS product_count, CASE WHEN c.active THEN \'active\' ELSE \'inactive\' END AS status FROM public.categories c LEFT JOIN public.products p ON p.category_id=c.id AND EXISTS (SELECT 1 FROM public.branch_products bp WHERE bp.product_id=p.id AND bp.branch_id=$1) GROUP BY c.id, c.name, c.fresh_claim_window_hours, c.active, c.sort_order ORDER BY c.sort_order ASC, c.id'],
  ['pricing-list', ['accountant', 'content_editor', 'warehouse'], 'SELECT p.sku_code, p.name, p.sale_mode, COALESCE(bp.regular_price_vnd, p.base_price_vnd) AS regular_price_vnd, bp.promo_price_vnd, bp.online_available_qty AS stock, CASE WHEN bp.is_selling THEN \'active\' ELSE \'inactive\' END AS status FROM public.branch_products bp JOIN public.products p ON p.id=bp.product_id WHERE bp.branch_id=$1 ORDER BY p.name ASC'],
  ['stock-ledger', ['warehouse', 'picker', 'accountant'], 'SELECT m.id, m.product_id, m.bucket, m.movement_type, m.qty_delta, m.available_after, m.reference_id, m.actor_label, m.created_at FROM public.stock_movements m WHERE m.branch_id=$1 ORDER BY m.id DESC'],
  ['purchase-orders', ['warehouse', 'accountant'], 'SELECT po.id, s.name AS supplier_name, po.status, po.total_cost_vnd, po.paid_amount_vnd, po.expected_at, po.created_at FROM public.purchase_orders po JOIN public.suppliers s ON s.id=po.supplier_id WHERE po.branch_id=$1 ORDER BY po.created_at DESC, po.id'],
  ['returns', ['cskh', 'accountant', 'warehouse'], 'SELECT r.id, r.order_id, r.return_type, r.reason_category, r.approved_refund_vnd, CASE WHEN r.requires_second_approval THEN \'dual_control\' ELSE \'single_level\' END AS approval_tier, r.status, r.created_at FROM public.order_returns r JOIN public.orders o ON o.id=r.order_id WHERE o.branch_id=$1 ORDER BY r.created_at DESC, r.id'],
  ['loyalty', ['cskh', 'content_editor'], 'SELECT t.id, t.name, t.min_lifetime_spend_vnd, t.earn_multiplier, (SELECT count(*)::int FROM public.loyalty_accounts a JOIN public.orders o ON o.buyer_customer_id=a.customer_id WHERE a.tier_id=t.id AND o.branch_id=$1) AS member_count FROM public.loyalty_tiers t ORDER BY t.sort_order ASC'],
  ['policies', ['content_editor', 'cskh'], 'SELECT p.policy_type, p.version_number, p.title, p.status, p.effective_from, p.created_at FROM public.policy_versions p WHERE $1 IS NOT NULL ORDER BY p.policy_type ASC, p.version_number DESC'],
  ['accounting-periods', ['accountant'], 'SELECT ap.id, ap.period_start, ap.period_end, ap.status, ap.locked_at, ap.created_at FROM public.accounting_periods ap WHERE ap.branch_id=$1 ORDER BY ap.period_start DESC'],
];

export function mountLists(router, pool, requireBranch, handler) {
  for (const [path, roles, query] of resources) {
    router.get('/' + path, requireBranch(['owner', 'branch_manager', ...roles]), handler(async (req, res) => {
      if (req.branchId === 'all') return res.status(400).json({ error: { code: 'SELECT_BRANCH' } });
      const offset = Number(req.query.offset ?? 0);
      if (!Number.isSafeInteger(offset) || offset < 0) return res.status(400).json({ error: { code: 'INVALID_OFFSET' } });
      const { rows } = await pool.query(query + ' LIMIT 51 OFFSET $2', [req.branchId, offset]);
      res.json({ items: rows.slice(0, 50), nextOffset: rows.length > 50 ? offset + 50 : null });
    }));
  }
}

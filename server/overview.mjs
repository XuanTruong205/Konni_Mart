export function mountOverview(router, pool, requireBranch, handler) {
  router.get('/overview', requireBranch(['owner','branch_manager']), handler(async (req,res) => {
    const days = Number(req.query.days ?? 7);
    if (![7,30].includes(days) || req.branchId==='all') return res.status(400).json({error:{code:'INVALID_SCOPE'}});
    const result = await pool.query(`
      WITH dates AS (
        SELECT (now() AT TIME ZONE 'Asia/Ho_Chi_Minh')::date-i AS day
        FROM generate_series(0,2*$2::int-1) i
      ), current_period AS (
        SELECT min(day)+$2::int AS start_day, max(day) AS end_day FROM dates
      ), daily AS (
        SELECT day, COALESCE(sum(amount_vnd),0) AS total
        FROM dates LEFT JOIN public.payment_transactions p ON p.branch_id=$1 AND p.status='succeeded'
          AND (p.paid_at AT TIME ZONE 'Asia/Ho_Chi_Minh')::date=day GROUP BY day
      )
      SELECT (SELECT json_agg(json_build_object('date',day,'value',total) ORDER BY day) FROM daily WHERE day >= (SELECT max(day) FROM dates)-($2::int-1)) AS daily,
        (SELECT json_agg(total ORDER BY day) FROM daily WHERE day < (SELECT max(day) FROM dates)-($2::int-1)) AS previous,
        count(*) FILTER (WHERE (created_at AT TIME ZONE 'Asia/Ho_Chi_Minh')::date BETWEEN (SELECT max(day) FROM dates)-($2::int-1) AND (SELECT max(day) FROM dates))::int AS orders,
        (SELECT COALESCE(json_agg(r),'[]') FROM (SELECT id,order_status,agreed_payable_vnd FROM public.orders WHERE branch_id=$1 ORDER BY order_number DESC LIMIT 5) r) AS recent,
        (SELECT COALESCE(json_agg(t),'[]') FROM (
          SELECT i.product_id, max(i.product_name_snapshot) AS name,sum(i.fulfilled_qty-i.refunded_qty) AS qty
          FROM public.order_items i JOIN public.orders o ON o.id=i.order_id
          WHERE o.branch_id=$1 AND o.order_status='completed' AND (o.created_at AT TIME ZONE 'Asia/Ho_Chi_Minh')::date BETWEEN (SELECT max(day) FROM dates)-($2::int-1) AND (SELECT max(day) FROM dates)
          GROUP BY i.product_id HAVING sum(i.fulfilled_qty-i.refunded_qty)>0 ORDER BY qty DESC,i.product_id LIMIT 5
        ) t) AS top,
        (SELECT COALESCE(json_agg(channel), '[]') FROM (
          SELECT o.source_channel AS source, sum(p.amount_vnd) AS value
          FROM public.payment_transactions p
          JOIN public.orders o ON o.id=p.order_id AND o.branch_id=p.branch_id
          CROSS JOIN current_period
          WHERE p.branch_id=$1 AND p.status='succeeded'
            AND (p.paid_at AT TIME ZONE 'Asia/Ho_Chi_Minh')::date BETWEEN start_day AND end_day
          GROUP BY o.source_channel ORDER BY sum(p.amount_vnd) DESC, o.source_channel
        ) channel) AS channels,
        (SELECT COALESCE(json_agg(delivery), '[]') FROM (
          SELECT o.id, o.fulfillment_status, o.order_status, o.payment_method, o.agreed_payable_vnd
          FROM public.orders o
          JOIN public.delivery_slot_capacities slot ON slot.id=o.slot_capacity_id AND slot.branch_id=o.branch_id
          CROSS JOIN current_period
          WHERE o.branch_id=$1 AND o.fulfillment_method='delivery' AND slot.service_date=end_day
            AND o.order_status NOT IN ('cancelled','completed') AND o.fulfillment_status<>'delivered'
          ORDER BY o.order_number DESC LIMIT 8
        ) delivery) AS deliveries,
        count(*) FILTER (WHERE order_status='pending')::int AS pending,
        count(*) FILTER (WHERE order_status='pending' AND payment_method='cod' AND created_at<=now()-interval '10 minutes')::int AS overdue,
        count(*) FILTER (WHERE fulfillment_status='picking' AND order_status<>'cancelled')::int AS picking,
        count(*) FILTER (WHERE fulfillment_status='out_for_delivery')::int AS delivering,
        count(*) FILTER (WHERE fulfillment_status='awaiting_customer')::int AS waiting,
        (SELECT count(*)::int FROM public.branch_products WHERE branch_id=$1 AND is_selling AND online_available_qty<=reorder_point) AS low,
        (SELECT count(*)::int FROM public.order_returns r JOIN public.orders o ON o.id=r.order_id WHERE o.branch_id=$1 AND r.status='pending') AS approvals
      FROM public.orders WHERE branch_id=$1`,[req.branchId,days]);
    res.json(result.rows[0]);
  }));
}

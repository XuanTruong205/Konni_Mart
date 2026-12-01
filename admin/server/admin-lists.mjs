const resources = [
  ['customers',["cskh"], 'SELECT c.id,c.full_name,count(*) AS order_count,max(o.created_at) AS last_order FROM public.customers c JOIN public.orders o ON o.buyer_customer_id=c.id WHERE o.branch_id=$1 GROUP BY c.id,c.full_name ORDER BY last_order DESC,c.id'],
  ['batches',["warehouse"], 'SELECT batch_code,product_id,remaining_qty,expires_at,status FROM public.inventory_batches WHERE branch_id=$1 ORDER BY expires_at,id'],
  ['documents',["warehouse"], 'SELECT id,doc_type,status,created_at FROM public.inventory_documents WHERE branch_id=$1 ORDER BY created_at DESC,id'],
  ['suppliers',["warehouse"], 'SELECT s.id,s.name,s.payment_terms FROM public.suppliers s WHERE EXISTS (SELECT 1 FROM public.purchase_orders p WHERE p.supplier_id=s.id AND p.branch_id=$1) OR EXISTS (SELECT 1 FROM public.inventory_batches b WHERE b.supplier_id=s.id AND b.branch_id=$1) ORDER BY s.name,s.id'],
  ['payments',["accountant"], 'SELECT id,order_id,provider,amount_vnd,status,paid_at FROM public.payment_transactions WHERE branch_id=$1 ORDER BY created_at DESC,id'],
  ['refunds',["accountant"], 'SELECT id,order_id,payout_method,amount_vnd,status FROM public.refund_payouts WHERE branch_id=$1 ORDER BY id'],
  ['reviews',["cskh"], 'SELECT r.id,r.product_id,r.rating,r.comment,r.status FROM public.product_reviews r JOIN public.orders o ON o.id=r.order_id WHERE o.branch_id=$1 ORDER BY r.created_at DESC,r.id'],
  ['logs',[], 'SELECT id,actor_label,action,target_type,created_at FROM public.audit_logs WHERE branch_id=$1 ORDER BY id DESC'],
  ['orders',['picker','cskh','accountant'], 'SELECT id, order_status, fulfillment_status, payment_status, version FROM public.orders WHERE branch_id=$1 ORDER BY order_number DESC'],
  ['shipments',['warehouse','shipper'], 'SELECT s.id,s.order_id,s.shipment_type,s.cod_expected_vnd FROM public.delivery_shipments s JOIN public.orders o ON o.id=s.order_id WHERE o.branch_id=$1 ORDER BY s.id DESC'],
  ['promotions',['content_editor'], 'SELECT code,title,promo_type FROM public.promotions WHERE applicable_branch_ids IS NULL OR $1=ANY(applicable_branch_ids) ORDER BY code'],
  ['tickets',['cskh'], 'SELECT id,order_id,category,priority,status FROM public.support_tickets WHERE branch_id=$1 ORDER BY created_at DESC,id'],
  ['reconciliations',['accountant'], 'SELECT id,status,expected_total_vnd,handed_over_total_vnd,variance_vnd FROM public.cod_reconciliations WHERE branch_id=$1 ORDER BY created_at DESC,id'],
  ['cms',['content_editor'], 'SELECT id,title_note,status,published_at FROM public.cms_revisions WHERE branch_id=$1 OR branch_id IS NULL ORDER BY id DESC'],
  ['staff',[], 'SELECT u.full_name,u.status,r.role,u.id FROM public.staff_users u JOIN public.staff_branch_roles r ON r.staff_id=u.id WHERE r.branch_id=$1 ORDER BY u.full_name,u.id,r.role'],
];

export function mountLists(router,pool,requireBranch,handler) {
  for (const [path,roles,query] of resources) {
    router.get('/'+path,requireBranch(['owner','branch_manager',...roles]),handler(async(req,res)=>{
      if (req.branchId==='all') return res.status(400).json({error:{code:'SELECT_BRANCH'}});
      const offset=Number(req.query.offset ?? 0);
      if (!Number.isSafeInteger(offset) || offset<0) return res.status(400).json({error:{code:'INVALID_OFFSET'}});
      const {rows}=await pool.query(query+' LIMIT 51 OFFSET $2',[req.branchId,offset]);
      res.json({items:rows.slice(0,50),nextOffset:rows.length>50?offset+50:null});
    }));
  }
}


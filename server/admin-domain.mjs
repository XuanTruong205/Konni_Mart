import { getStoreSetting, listCategories, listProducts, listPromotions } from './db.mjs';

export function maskPhone(phone = '') {
  const s = String(phone).trim();
  if (s.length < 7) return s;
  return `${s.slice(0, 3)} *** ${s.slice(-4)}`;
}

export function maskAddress(addr = '') {
  const s = String(addr).trim();
  if (s.length <= 14) return '***';
  return `*** ${s.slice(-14)}`;
}

const vnDateFmt = new Intl.DateTimeFormat('en-CA', {
  timeZone: 'Asia/Ho_Chi_Minh',
  year: 'numeric',
  month: '2-digit',
  day: '2-digit',
});

/** Return YYYY-MM-DD in Asia/Ho_Chi_Minh (UTC+7) for consistent date filtering across timezones. */
export function vnDateYmd(iso) {
  const ts = Date.parse(String(iso || ''));
  if (!Number.isFinite(ts)) return '';
  return vnDateFmt.format(new Date(ts));
}

/** Check whether an ISO timestamp falls within optional YYYY-MM-DD bounds in Asia/Ho_Chi_Minh. */
export function inVnDateRange(iso, from = '', to = '') {
  if (!from && !to) return true;
  const day = vnDateYmd(iso);
  if (!day) return false;
  if (from && day < from) return false;
  if (to && day > to) return false;
  return true;
}

export async function parseOrders(db) {
  const rows = await db.all('SELECT data FROM orders ORDER BY created_at DESC, id DESC');
  return rows.map(r => JSON.parse(r.data));
}

export async function computeOverviewMetrics(db, days = 30, granularity = 'day') {
  const periodDays = [7, 30, 90].includes(Number(days)) ? Number(days) : 30;
  const gran = ['day', 'week', 'month'].includes(granularity) ? granularity : 'day';
  const now = Date.now();
  const msDay = 86400000;
  const startCur = now - periodDays * msDay;
  const startPrev = startCur - periodDays * msDay;

  const [
    orders,
    products,
    categories,
    settings,
    returns,
    codRows,
    batches,
    branchRow,
    staffRow,
    wasteRows,
  ] = await Promise.all([
    parseOrders(db),
    listProducts(db),
    listCategories(db, true),
    getStoreSetting(db, 'store', {}),
    db.all('SELECT * FROM order_returns'),
    db.all('SELECT * FROM cod_reconciliations'),
    db.all('SELECT * FROM inventory_batches WHERE remaining_qty > 0'),
    db.get('SELECT COUNT(*) AS count FROM branches WHERE active = 1'),
    db.get('SELECT COUNT(*) AS count FROM admin_users WHERE active = 1'),
    db.all("SELECT delta, unit_cost FROM stock_movements WHERE type = 'waste' AND created_at >= ?", new Date(startCur).toISOString()),
  ]);
  const branchCount = branchRow.count;
  const staffCount = staffRow.count;

  const reconciledOrderIds = new Set();
  let reconciledCodTotal = 0;
  let prevReconciledCodTotal = 0;
  for (const r of codRows) {
    reconciledCodTotal += r.actual_amount || 0;
    const recTime = Date.parse(r.created_at || '') || 0;
    if (recTime >= startPrev && recTime < startCur) prevReconciledCodTotal += r.actual_amount || 0;
    try {
      for (const id of JSON.parse(r.order_ids || '[]')) reconciledOrderIds.add(id);
    } catch { /* ignore malformed */ }
  }

  let gmv = 0;
  let prevGmv = 0;
  let completedRevenue = 0;
  let prevCompletedRevenue = 0;
  let discountTotal = 0;
  let shippingTotal = 0;
  let unreconciledCod = 0;
  const statusCounts = { pending: 0, confirmed: 0, shipping: 0, completed: 0, cancelled: 0 };

  const catRevenue = new Map(categories.map(c => [c.id, { id: c.id, name: c.name, revenue: 0, prevRevenue: 0, qty: 0 }]));
  const productMap = new Map(products.map(p => [p.id, p]));
  const prodStats = new Map();

  const bucketCount = gran === 'month' ? 6 : gran === 'week' ? 8 : (periodDays === 7 ? 7 : 14);
  const spanDays = gran === 'month' ? 180 : gran === 'week' ? 56 : periodDays;
  const bucketStart = now - spanDays * msDay;
  const bucketMs = (spanDays * msDay) / bucketCount;
  const curBuckets = Array.from({ length: bucketCount }, (_, idx) => {
    const t = bucketStart + idx * bucketMs;
    const d = new Date(t);
    const label = gran === 'month'
      ? `T${d.getMonth() + 1}/${String(d.getFullYear()).slice(-2)}`
      : `${d.getDate()}/${d.getMonth() + 1}`;
    return { label, revenue: 0, orders: 0, prevRevenue: 0 };
  });

  for (const o of orders) {
    statusCounts[o.status] = (statusCounts[o.status] || 0) + 1;
    const createdMs = Date.parse(o.createdAt || '') || 0;

    if (createdMs >= startCur) {
      if (o.status !== 'cancelled') {
        gmv += o.total || 0;
        discountTotal += o.discount || 0;
        shippingTotal += o.shipping || 0;
      }
      if (o.status === 'completed') completedRevenue += o.total || 0;
    } else if (createdMs >= startPrev) {
      if (o.status !== 'cancelled') prevGmv += o.total || 0;
      if (o.status === 'completed') prevCompletedRevenue += o.total || 0;
    }

    if (createdMs >= bucketStart && o.status === 'completed') {
      const bIdx = Math.min(bucketCount - 1, Math.max(0, Math.floor((createdMs - bucketStart) / bucketMs)));
      curBuckets[bIdx].revenue += o.total || 0;
      curBuckets[bIdx].orders += 1;
    } else if (createdMs >= bucketStart - spanDays * msDay && createdMs < bucketStart && o.status === 'completed') {
      const bIdx = Math.min(bucketCount - 1, Math.max(0, Math.floor((createdMs - (bucketStart - spanDays * msDay)) / bucketMs)));
      curBuckets[bIdx].prevRevenue += o.total || 0;
    }

    if (o.status === 'completed' && !reconciledOrderIds.has(o.id)) {
      unreconciledCod += o.total || 0;
    }

    if (o.status !== 'cancelled') {
      const inCurrent = createdMs >= startCur;
      const inPrev = createdMs >= startPrev && createdMs < startCur;
      for (const item of o.items || []) {
        const prod = productMap.get(item.productId);
        if (prod && catRevenue.has(prod.categoryId)) {
          const entry = catRevenue.get(prod.categoryId);
          if (inCurrent || createdMs === 0) {
            entry.revenue += item.total || 0;
            entry.qty += item.quantity || 0;
          } else if (inPrev) {
            entry.prevRevenue += item.total || 0;
          }
        }
        const ps = prodStats.get(item.productId) || {
          id: item.productId,
          name: item.name,
          image: prod?.image || item.image || '',
          qty: 0,
          revenue: 0,
          prevRevenue: 0,
        };
        if (inCurrent || createdMs === 0) {
          ps.qty += item.quantity || 0;
          ps.revenue += item.total || 0;
        } else if (inPrev) {
          ps.prevRevenue += item.total || 0;
        }
        prodStats.set(item.productId, ps);
      }
    }
  }

  const refundTotal = returns
    .filter(r => r.status === 'approved' && Date.parse(r.created_at) >= startCur)
    .reduce((sum, r) => sum + (r.refund_amount || 0), 0);
  const wasteLoss = wasteRows.reduce((sum, w) => sum + Math.abs(w.delta || 0) * (w.unit_cost || 0), 0);

  const slaPendingMs = (settings.slaPendingMinutes || 15) * 60000;
  const slaDeliveryMs = (settings.slaDeliveryHours || 4) * 3600000;
  const overduePending = orders.filter(o => o.status === 'pending' && now - (Date.parse(o.createdAt) || 0) > slaPendingMs);
  const overdueDelivery = orders.filter(o => o.status === 'shipping' && now - (Date.parse(o.updatedAt || o.createdAt) || 0) > slaDeliveryMs);
  const failedDelivery = orders.filter(o => o.fulfillmentStage === 'failed_attempt' && o.status !== 'cancelled' && o.status !== 'completed');
  const highRiskPending = orders.filter(o => o.status === 'pending' && o.riskFlag === 'high_cod_risk');
  const lowStockProducts = products.filter(p => p.active !== false && p.stock > 0 && p.stock <= (p.lowStockThreshold ?? 10));
  const outOfStockActive = products.filter(p => p.active !== false && p.stock === 0);
  const expiringSoonBatches = batches.filter(b => {
    const exp = Date.parse(b.expires_at);
    return !Number.isNaN(exp) && exp <= now + 5 * msDay;
  });
  const [approvalsRow, ticketsRow, returnsRow] = await Promise.all([
    db.get("SELECT COUNT(*) AS count FROM approvals WHERE status = 'pending'"),
    db.get("SELECT COUNT(*) AS count FROM support_tickets WHERE status IN ('open', 'in_progress')"),
    db.get("SELECT COUNT(*) AS count FROM order_returns WHERE status = 'pending'"),
  ]);
  const pendingApprovals = approvalsRow.count;
  const openTickets = ticketsRow.count;
  const pendingReturns = returnsRow.count;

  const actionQueue = [];
  if (statusCounts.pending > 0) {
    actionQueue.push({
      id: 'pending-orders',
      severity: overduePending.length > 0 ? 'high' : 'medium',
      title: `${statusCounts.pending} đơn mới chờ xác nhận`,
      detail: overduePending.length > 0 ? `${overduePending.length} đơn đã quá SLA ${settings.slaPendingMinutes || 15} phút` : 'Cần xác nhận và soạn hàng sớm',
      target: 'orders:pending',
    });
  }
  if (highRiskPending.length > 0) {
    actionQueue.push({
      id: 'high-risk-cod',
      severity: 'high',
      title: `${highRiskPending.length} đơn COD mới từ khách rủi ro cao`,
      detail: 'Cần gọi điện xác nhận kỹ địa chỉ trước khi xuất kho',
      target: 'orders:pending',
    });
  }
  if (failedDelivery.length > 0 || overdueDelivery.length > 0) {
    actionQueue.push({
      id: 'delivery-alerts',
      severity: 'high',
      title: `${failedDelivery.length + overdueDelivery.length} đơn giao hàng cần kiểm tra`,
      detail: `${failedDelivery.length} giao thất bại · ${overdueDelivery.length} quá SLA giao`,
      target: 'orders:shipping',
    });
  }
  if (lowStockProducts.length + outOfStockActive.length > 0) {
    actionQueue.push({
      id: 'low-stock',
      severity: outOfStockActive.length > 0 ? 'high' : 'medium',
      title: `${lowStockProducts.length + outOfStockActive.length} sản phẩm sắp hết / hết hàng`,
      detail: `${outOfStockActive.length} mặt hàng hết tồn kho nhưng vẫn đang mở bán`,
      target: 'products:low',
    });
  }
  if (expiringSoonBatches.length > 0) {
    actionQueue.push({
      id: 'expiring-batches',
      severity: 'high',
      title: `${expiringSoonBatches.length} lô hàng sắp hết hạn`,
      detail: 'Kiểm tra để xả hàng hoặc hủy bỏ kịp thời',
      target: 'batches:expiring',
    });
  }
  if (pendingReturns > 0) {
    actionQueue.push({
      id: 'pending-returns',
      severity: 'medium',
      title: `${pendingReturns} yêu cầu hoàn tiền / đổi trả`,
      detail: 'Cần kiểm tra chứng từ và phê duyệt',
      target: 'returns',
    });
  }
  if (unreconciledCod > 0) {
    actionQueue.push({
      id: 'unreconciled-cod',
      severity: 'medium',
      title: `${unreconciledCod.toLocaleString('vi-VN')}đ COD chưa đối soát`,
      detail: 'Đơn đã hoàn tất nhưng chưa lập phiếu thu tiền từ shipper',
      target: 'cod',
    });
  }
  if (pendingApprovals > 0) {
    actionQueue.push({
      id: 'pending-approvals',
      severity: 'medium',
      title: `${pendingApprovals} yêu cầu chờ phê duyệt 2 lớp`,
      detail: 'Cần quản lý/chủ cửa hàng xem xét và duyệt',
      target: 'approvals',
    });
  }
  if (openTickets > 0) {
    actionQueue.push({
      id: 'open-tickets',
      severity: 'medium',
      title: `${openTickets} phiếu CSKH / khiếu nại đang mở`,
      detail: 'Khách hàng đang chờ phản hồi hoặc xử lý bù đơn',
      target: 'tickets',
    });
  }

  // Attention products (combine out-of-stock, low-stock, and nearest expiring batch)
  const batchByProduct = new Map();
  for (const b of expiringSoonBatches) {
    const cur = batchByProduct.get(b.product_id);
    if (!cur || b.expires_at < cur.expires_at) batchByProduct.set(b.product_id, b);
  }
  const attentionMap = new Map();
  for (const p of [...outOfStockActive, ...lowStockProducts]) {
    const b = batchByProduct.get(p.id);
    const daysLeft = b ? Math.ceil((Date.parse(b.expires_at) - now) / msDay) : null;
    attentionMap.set(p.id, {
      id: p.id,
      name: p.name,
      stock: p.stock,
      status: p.stock === 0 ? 'Hết hàng' : 'Sắp hết hàng',
      tone: p.stock === 0 ? 'red' : 'amber',
      expiresAt: b?.expires_at || '',
      daysLeft,
    });
  }
  for (const b of expiringSoonBatches) {
    if (!attentionMap.has(b.product_id)) {
      const p = productMap.get(b.product_id);
      if (p) {
        const daysLeft = Math.ceil((Date.parse(b.expires_at) - now) / msDay);
        attentionMap.set(p.id, {
          id: p.id,
          name: p.name,
          stock: p.stock,
          status: 'Sắp hết hạn',
          tone: 'purple',
          expiresAt: b.expires_at,
          daysLeft,
        });
      }
    }
  }

  const recentOrders = orders.slice(0, 6).map(o => ({
    id: o.id,
    customerName: o.customer?.name || 'Khách hàng',
    total: o.total || 0,
    status: o.status,
    createdAt: o.createdAt,
  }));

  const taskItems = [];
  for (const o of orders.filter(x => x.status === 'pending').slice(0, 8)) {
    const mins = Math.max(1, Math.round((now - (Date.parse(o.createdAt) || now)) / 60000));
    const slaLimit = settings.slaPendingMinutes || 15;
    const overdue = mins > slaLimit;
    taskItems.push({
      id: `task-ord-${o.id}`,
      category: 'orders',
      title: 'Xác nhận đơn hàng',
      refId: o.id,
      detail: `${o.items?.length || 0} sản phẩm · ${(o.total || 0).toLocaleString('vi-VN')} đ`,
      priority: overdue ? 'high' : 'medium',
      slaText: overdue ? `Quá ${mins - slaLimit} phút` : `Còn ${slaLimit - mins} phút`,
      statusText: 'Chờ xử lý',
      target: 'orders:pending',
    });
  }
  for (const o of [...failedDelivery, ...overdueDelivery].slice(0, 6)) {
    taskItems.push({
      id: `task-del-${o.id}`,
      category: 'delivery',
      title: o.fulfillmentStage === 'failed_attempt' ? 'Xử lý giao thất bại' : 'Kiểm tra đơn đang giao',
      refId: o.id,
      detail: `${o.customer?.name || 'Khách'} · ${o.shipperName || 'Chưa gán shipper'}`,
      priority: 'high',
      slaText: o.fulfillmentStage === 'failed_attempt' ? 'Giao lỗi' : 'Quá SLA giao',
      statusText: 'Đang chờ',
      target: 'orders:shipping',
    });
  }
  for (const p of [...outOfStockActive, ...lowStockProducts].slice(0, 6)) {
    taskItems.push({
      id: `task-stk-${p.id}`,
      category: 'inventory',
      title: 'Bổ sung tồn kho',
      refId: p.id,
      detail: `${p.name} · Tồn: ${p.stock}`,
      priority: p.stock === 0 ? 'high' : 'medium',
      slaText: p.stock === 0 ? 'Hết hàng' : 'Cần nhập',
      statusText: p.stock === 0 ? 'Khẩn cấp' : 'Cần nhập',
      target: 'products:low',
    });
  }
  for (const b of expiringSoonBatches.slice(0, 5)) {
    const prod = productMap.get(b.product_id);
    const dLeft = Math.ceil((Date.parse(b.expires_at) - now) / msDay);
    taskItems.push({
      id: `task-bat-${b.id}`,
      category: 'inventory',
      title: 'Lô cận hạn',
      refId: b.batch_code,
      detail: `${prod?.name || b.product_id} · HSD: ${b.expires_at}`,
      priority: dLeft <= 2 ? 'high' : 'medium',
      slaText: dLeft <= 0 ? 'Đã hết hạn' : `Còn ${dLeft} ngày`,
      statusText: 'Theo dõi',
      target: 'batches:expiring',
    });
  }
  if (unreconciledCod > 0) {
    const unreconciledCount = orders.filter(o => o.status === 'completed' && !reconciledOrderIds.has(o.id)).length;
    taskItems.push({
      id: 'task-cod-unrec',
      category: 'cod',
      title: 'Đối soát COD',
      refId: 'COD-PENDING',
      detail: `${unreconciledCount} đơn · Tổng: ${unreconciledCod.toLocaleString('vi-VN')} đ`,
      priority: 'low',
      slaText: 'Trong ngày',
      statusText: 'Chờ đối soát',
      target: 'cod',
    });
  }
  if (pendingApprovals > 0) {
    taskItems.push({
      id: 'task-apr',
      category: 'other',
      title: 'Duyệt yêu cầu 2 lớp',
      refId: 'APPROVAL',
      detail: `${pendingApprovals} yêu cầu đang chờ quản lý duyệt`,
      priority: 'medium',
      slaText: 'Cần duyệt',
      statusText: 'Chờ duyệt',
      target: 'approvals',
    });
  }
  if (openTickets > 0) {
    taskItems.push({
      id: 'task-tkt',
      category: 'other',
      title: 'Phản hồi CSKH & khiếu nại',
      refId: 'TICKETS',
      detail: `${openTickets} phiếu hỗ trợ đang mở`,
      priority: 'medium',
      slaText: 'Đang mở',
      statusText: 'Chờ xử lý',
      target: 'tickets',
    });
  }

  return {
    periodDays,
    granularity: gran,
    financials: {
      gmv,
      prevGmv,
      completedRevenue,
      prevCompletedRevenue,
      reconciledCodTotal,
      prevReconciledCodTotal,
      unreconciledCod,
      discountTotal,
      shippingTotal,
      refundTotal,
      wasteLoss,
    },
    statusCounts,
    inventorySummary: {
      totalSkus: products.length,
      activeSkus: products.filter(p => p.active !== false).length,
      lowStockCount: lowStockProducts.length,
      outOfStockCount: outOfStockActive.length,
      expiringBatchesCount: expiringSoonBatches.length,
    },
    storeSummary: {
      branchCount,
      staffCount,
    },
    series: curBuckets,
    categoryBreakdown: [...catRevenue.values()].sort((a, b) => b.revenue - a.revenue),
    topProducts: [...prodStats.values()].sort((a, b) => b.revenue - a.revenue).slice(0, 8),
    attentionProducts: [...attentionMap.values()].slice(0, 6),
    recentOrders,
    taskItems,
    actionQueue,
  };
}

export async function computeCustomersCrm(db, { maskPii = false } = {}) {
  const [orders, noteRows, loyaltyCfg, ledgerRows] = await Promise.all([
    parseOrders(db),
    db.all('SELECT * FROM customer_notes'),
    getStoreSetting(db, 'loyalty', { enabled: true, earnPerAmount: 10000, tiers: [] }),
    db.all('SELECT phone, SUM(points_delta) AS pts FROM loyalty_ledger GROUP BY phone'),
  ]);
  const notes = new Map(noteRows.map(n => [n.phone, n]));
  const manualPoints = new Map(ledgerRows.map(r => [r.phone, r.pts || 0]));

  const map = new Map();
  for (const o of orders) {
    const phone = o.customer?.phone;
    if (!phone) continue;
    const entry = map.get(phone) || {
      phone,
      name: o.customer.name,
      addresses: new Set(),
      areas: new Set(),
      orderCount: 0,
      completedCount: 0,
      cancelledCount: 0,
      failedCount: 0,
      totalSpent: 0,
      lastOrderAt: o.createdAt,
      orders: [],
    };
    entry.orderCount += 1;
    if (o.status === 'completed') {
      entry.completedCount += 1;
      entry.totalSpent += o.total || 0;
    }
    if (o.status === 'cancelled') entry.cancelledCount += 1;
    if (o.fulfillmentStage === 'failed_attempt') entry.failedCount += 1;
    if (o.customer?.address) entry.addresses.add(o.customer.address);
    if (o.deliveryArea) entry.areas.add(o.deliveryArea);
    if ((o.createdAt || '') > (entry.lastOrderAt || '')) {
      entry.lastOrderAt = o.createdAt;
      entry.name = o.customer.name;
    }
    entry.orders.push({ id: o.id, total: o.total, status: o.status, createdAt: o.createdAt });
    map.set(phone, entry);
  }

  const earnStep = loyaltyCfg.earnPerAmount || 10000;
  const tiers = [...(loyaltyCfg.tiers || [])].sort((a, b) => (b.minSpend || 0) - (a.minSpend || 0));

  return [...map.values()].map(c => {
    const cancelRate = c.orderCount ? Math.round((c.cancelledCount / c.orderCount) * 100) : 0;
    const noteRow = notes.get(c.phone);
    const autoRisk = (c.cancelledCount >= 2 || c.failedCount >= 2 || (c.orderCount >= 2 && cancelRate >= 50))
      ? 'high'
      : c.cancelledCount === 1 || c.failedCount === 1 ? 'medium' : 'low';
    const riskLevel = noteRow?.risk_override || autoRisk;
    const earnedPts = loyaltyCfg.enabled ? Math.floor(c.totalSpent / earnStep) : 0;
    const points = Math.max(0, earnedPts + (manualPoints.get(c.phone) || 0));
    const tierObj = tiers.find(t => c.totalSpent >= (t.minSpend || 0)) || { id: 'member', name: 'Thành viên' };

    return {
      phone: maskPii ? maskPhone(c.phone) : c.phone,
      rawPhoneHash: c.phone,
      name: c.name,
      areas: [...c.areas],
      latestAddress: maskPii ? maskAddress([...c.addresses][0] || '') : ([...c.addresses][0] || ''),
      orderCount: c.orderCount,
      completedCount: c.completedCount,
      cancelledCount: c.cancelledCount,
      failedCount: c.failedCount,
      cancelRate,
      totalSpent: c.totalSpent,
      lastOrderAt: c.lastOrderAt,
      riskLevel,
      points,
      tier: tierObj.name,
      tags: noteRow ? JSON.parse(noteRow.tags || '[]') : [],
      note: noteRow?.note || '',
      recentOrders: c.orders.slice(0, 8),
    };
  }).sort((a, b) => b.totalSpent - a.totalSpent);
}

export async function computeReportsAndIncidents(db) {
  const [
    orders,
    products,
    categories,
    promotions,
    movements,
    returns,
    searchRows,
    zeroSearches,
    stocktakeRow,
    dbHealth,
  ] = await Promise.all([
    parseOrders(db),
    listProducts(db),
    listCategories(db, true),
    listPromotions(db, true),
    db.all('SELECT * FROM stock_movements ORDER BY id DESC LIMIT 500'),
    db.all('SELECT * FROM order_returns'),
    db.all('SELECT MIN(query) AS query, COUNT(*) AS hits, MIN(result_count) AS "minResults", MAX(created_at) AS "lastAt" FROM search_events GROUP BY LOWER(query) ORDER BY hits DESC LIMIT 30'),
    db.all('SELECT MIN(query) AS query, COUNT(*) AS hits, MAX(created_at) AS "lastAt" FROM search_events WHERE result_count = 0 GROUP BY LOWER(query) ORDER BY hits DESC LIMIT 20'),
    db.get("SELECT COUNT(*) AS count FROM stocktakes WHERE status = 'draft'"),
    db.healthLabel(),
  ]);
  const prodMap = new Map(products.map(p => [p.id, p]));

  let completedGross = 0;
  let estimatedCogs = 0;
  let totalDiscounts = 0;
  let totalShipping = 0;
  const promoUsage = new Map(promotions.map(p => [p.code, { code: p.code, title: p.title, uses: 0, discountSum: 0, revenueSum: 0 }]));

  for (const o of orders) {
    if (o.status === 'cancelled') continue;
    if (o.coupon && promoUsage.has(o.coupon)) {
      const pu = promoUsage.get(o.coupon);
      pu.uses += 1;
      pu.discountSum += o.discount || 0;
      pu.revenueSum += o.total || 0;
    }
    if (o.status === 'completed') {
      completedGross += o.subtotal || 0;
      totalDiscounts += o.discount || 0;
      totalShipping += o.shipping || 0;
      for (const item of o.items || []) {
        const p = prodMap.get(item.productId);
        const unitCost = p?.costPrice ? Number(p.costPrice) : Math.round((item.price || 0) * 0.68);
        estimatedCogs += unitCost * (item.quantity || 0);
      }
    }
  }

  const approvedRefunds = returns.filter(r => r.status === 'approved').reduce((s, r) => s + (r.refund_amount || 0), 0);
  const wasteValue = movements.filter(m => m.type === 'waste').reduce((s, m) => s + Math.abs(m.delta) * (m.unit_cost || 0), 0);
  const netRevenue = completedGross - totalDiscounts - approvedRefunds;
  const grossProfit = netRevenue - estimatedCogs - wasteValue;

  const inventoryValuation = products.reduce((sum, p) => {
    const unitCost = p.costPrice ? Number(p.costPrice) : Math.round(p.price * 0.68);
    return sum + p.stock * unitCost;
  }, 0);

  const incidents = [];
  for (const p of products) {
    if (p.active !== false && p.stock === 0) {
      incidents.push({ id: `oos-${p.id}`, severity: 'high', area: 'Hàng hóa', title: `${p.name} hết hàng nhưng vẫn đang bật bán`, target: p.id });
    }
    if (p.costPrice && p.price < p.costPrice) {
      incidents.push({ id: `margin-${p.id}`, severity: 'high', area: 'Giá bán', title: `${p.name} có giá bán (${p.price}đ) thấp hơn giá vốn (${p.costPrice}đ)`, target: p.id });
    }
    if (!String(p.image || '').startsWith('https://')) {
      incidents.push({ id: `img-${p.id}`, severity: 'medium', area: 'Nội dung', title: `${p.name} thiếu URL ảnh HTTPS hợp lệ`, target: p.id });
    }
  }
  const catIds = new Set(categories.map(c => c.id));
  for (const p of products) {
    if (!catIds.has(p.categoryId)) {
      incidents.push({ id: `cat-${p.id}`, severity: 'high', area: 'Danh mục', title: `${p.name} trỏ tới danh mục không tồn tại (${p.categoryId})`, target: p.id });
    }
  }
  const draftStocktakes = stocktakeRow.count;
  if (draftStocktakes > 0) {
    incidents.push({ id: 'draft-stocktakes', severity: 'low', area: 'Kho vận', title: `${draftStocktakes} phiếu kiểm kê chưa hoàn tất`, target: 'stocktakes' });
  }

  return {
    profitLoss: {
      completedGross,
      totalDiscounts,
      approvedRefunds,
      netRevenue,
      estimatedCogs,
      wasteValue,
      totalShippingCollected: totalShipping,
      grossProfit,
      marginPercent: netRevenue > 0 ? Math.round((grossProfit / netRevenue) * 1000) / 10 : 0,
    },
    inventoryValuation,
    promotionPerformance: [...promoUsage.values()],
    searchAnalytics: {
      topQueries: searchRows,
      zeroResultQueries: zeroSearches,
    },
    incidents,
    health: {
      sqliteWal: dbHealth,
      totalOrders: orders.length,
      totalProducts: products.length,
      totalMovements: movements.length,
      checkedAt: new Date().toISOString(),
    },
  };
}

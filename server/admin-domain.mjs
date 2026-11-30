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

export function parseOrders(db) {
  return db.prepare('SELECT data FROM orders ORDER BY created_at DESC').all().map(r => JSON.parse(r.data));
}

export function computeOverviewMetrics(db, days = 30) {
  const periodDays = [7, 30, 90].includes(Number(days)) ? Number(days) : 30;
  const now = Date.now();
  const msDay = 86400000;
  const startCur = now - periodDays * msDay;
  const startPrev = startCur - periodDays * msDay;

  const orders = parseOrders(db);
  const products = listProducts(db);
  const categories = listCategories(db, true);
  const settings = getStoreSetting(db, 'store', {});
  const returns = db.prepare('SELECT * FROM order_returns').all();
  const codRows = db.prepare('SELECT * FROM cod_reconciliations').all();
  const batches = db.prepare('SELECT * FROM inventory_batches WHERE remaining_qty > 0').all();
  const wasteRows = db.prepare("SELECT delta, unit_cost FROM stock_movements WHERE type = 'waste' AND created_at >= ?")
    .all(new Date(startCur).toISOString());

  const reconciledOrderIds = new Set();
  let reconciledCodTotal = 0;
  for (const r of codRows) {
    reconciledCodTotal += r.actual_amount || 0;
    try {
      for (const id of JSON.parse(r.order_ids || '[]')) reconciledOrderIds.add(id);
    } catch { /* ignore malformed */ }
  }

  let gmv = 0;
  let completedRevenue = 0;
  let prevCompletedRevenue = 0;
  let discountTotal = 0;
  let shippingTotal = 0;
  let unreconciledCod = 0;
  let pendingCount = 0;
  let shippingCount = 0;
  let completedCount = 0;
  let cancelledCount = 0;
  const statusCounts = { pending: 0, confirmed: 0, shipping: 0, completed: 0, cancelled: 0 };

  const catRevenue = new Map(categories.map(c => [c.id, { id: c.id, name: c.name, revenue: 0, qty: 0 }]));
  const productMap = new Map(products.map(p => [p.id, p]));
  const prodStats = new Map();

  // Build daily buckets
  const bucketCount = periodDays === 7 ? 7 : 14;
  const bucketMs = (periodDays * msDay) / bucketCount;
  const curBuckets = Array.from({ length: bucketCount }, (_, idx) => {
    const t = startCur + idx * bucketMs;
    const d = new Date(t);
    return {
      label: `${d.getDate()}/${d.getMonth() + 1}`,
      revenue: 0,
      orders: 0,
      prevRevenue: 0,
    };
  });

  for (const o of orders) {
    statusCounts[o.status] = (statusCounts[o.status] || 0) + 1;
    if (o.status === 'pending') pendingCount++;
    if (o.status === 'shipping') shippingCount++;
    if (o.status === 'completed') completedCount++;
    if (o.status === 'cancelled') cancelledCount++;

    const createdMs = Date.parse(o.createdAt || '') || 0;
    if (createdMs >= startCur) {
      if (o.status !== 'cancelled') {
        gmv += o.total || 0;
        discountTotal += o.discount || 0;
        shippingTotal += o.shipping || 0;
      }
      if (o.status === 'completed') {
        completedRevenue += o.total || 0;
        const bIdx = Math.min(bucketCount - 1, Math.max(0, Math.floor((createdMs - startCur) / bucketMs)));
        curBuckets[bIdx].revenue += o.total || 0;
        curBuckets[bIdx].orders += 1;
      }
    } else if (createdMs >= startPrev && o.status === 'completed') {
      prevCompletedRevenue += o.total || 0;
      const bIdx = Math.min(bucketCount - 1, Math.max(0, Math.floor((createdMs - startPrev) / bucketMs)));
      curBuckets[bIdx].prevRevenue += o.total || 0;
    }

    if (o.status === 'completed' && !reconciledOrderIds.has(o.id)) {
      unreconciledCod += o.total || 0;
    }

    if (o.status !== 'cancelled') {
      for (const item of o.items || []) {
        const prod = productMap.get(item.productId);
        if (prod && catRevenue.has(prod.categoryId)) {
          const entry = catRevenue.get(prod.categoryId);
          entry.revenue += item.total || 0;
          entry.qty += item.quantity || 0;
        }
        const ps = prodStats.get(item.productId) || { id: item.productId, name: item.name, qty: 0, revenue: 0 };
        ps.qty += item.quantity || 0;
        ps.revenue += item.total || 0;
        prodStats.set(item.productId, ps);
      }
    }
  }

  const refundTotal = returns
    .filter(r => r.status === 'approved' && Date.parse(r.created_at) >= startCur)
    .reduce((sum, r) => sum + (r.refund_amount || 0), 0);
  const wasteLoss = wasteRows.reduce((sum, w) => sum + Math.abs(w.delta || 0) * (w.unit_cost || 0), 0);

  // Action Queue / SLA alerts
  const slaPendingMs = (settings.slaPendingMinutes || 15) * 60000;
  const slaDeliveryMs = (settings.slaDeliveryHours || 4) * 3600000;
  const overduePending = orders.filter(o => o.status === 'pending' && now - (Date.parse(o.createdAt) || 0) > slaPendingMs);
  const overdueDelivery = orders.filter(o => o.status === 'shipping' && now - (Date.parse(o.updatedAt || o.createdAt) || 0) > slaDeliveryMs);
  const failedDelivery = orders.filter(o => o.fulfillmentStage === 'failed_attempt' && o.status !== 'cancelled' && o.status !== 'completed');
  const lowStockProducts = products.filter(p => p.active !== false && p.stock <= (p.lowStockThreshold ?? 10));
  const outOfStockActive = products.filter(p => p.active !== false && p.stock === 0);
  const expiringSoonBatches = batches.filter(b => {
    const exp = Date.parse(b.expires_at);
    return !Number.isNaN(exp) && exp <= now + 5 * msDay;
  });
  const pendingApprovals = db.prepare("SELECT COUNT(*) AS count FROM approvals WHERE status = 'pending'").get().count;
  const openTickets = db.prepare("SELECT COUNT(*) AS count FROM support_tickets WHERE status IN ('open', 'in_progress')").get().count;

  const actionQueue = [];
  if (statusCounts.pending > 0) {
    actionQueue.push({
      id: 'pending-orders',
      severity: overduePending.length > 0 ? 'high' : 'medium',
      title: `${statusCounts.pending} đơn chờ xác nhận`,
      detail: overduePending.length > 0 ? `${overduePending.length} đơn đã quá SLA ${settings.slaPendingMinutes || 15} phút` : 'Cần xác nhận và soạn hàng sớm',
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
  if (lowStockProducts.length > 0) {
    actionQueue.push({
      id: 'low-stock',
      severity: outOfStockActive.length > 0 ? 'high' : 'medium',
      title: `${lowStockProducts.length} sản phẩm sắp hết / hết hàng`,
      detail: `${outOfStockActive.length} mặt hàng hết tồn kho nhưng vẫn đang mở bán`,
      target: 'inventory:low',
    });
  }
  if (expiringSoonBatches.length > 0) {
    actionQueue.push({
      id: 'expiring-batches',
      severity: 'high',
      title: `${expiringSoonBatches.length} lô hàng cận hạn / hết hạn`,
      detail: 'Kiểm tra để xả hàng hoặc hủy bỏ kịp thời',
      target: 'batches:expiring',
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

  return {
    periodDays,
    financials: {
      gmv,
      completedRevenue,
      prevCompletedRevenue,
      reconciledCodTotal,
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
    series: curBuckets,
    categoryBreakdown: [...catRevenue.values()].sort((a, b) => b.revenue - a.revenue),
    topProducts: [...prodStats.values()].sort((a, b) => b.revenue - a.revenue).slice(0, 6),
    actionQueue,
  };
}

export function computeCustomersCrm(db, { maskPii = false } = {}) {
  const orders = parseOrders(db);
  const notes = new Map(db.prepare('SELECT * FROM customer_notes').all().map(n => [n.phone, n]));
  const loyaltyCfg = getStoreSetting(db, 'loyalty', { enabled: true, earnPerAmount: 10000, tiers: [] });
  const ledgerRows = db.prepare('SELECT phone, SUM(points_delta) AS pts FROM loyalty_ledger GROUP BY phone').all();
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

export function computeReportsAndIncidents(db) {
  const orders = parseOrders(db);
  const products = listProducts(db);
  const categories = listCategories(db, true);
  const promotions = listPromotions(db, true);
  const prodMap = new Map(products.map(p => [p.id, p]));
  const movements = db.prepare('SELECT * FROM stock_movements ORDER BY id DESC LIMIT 500').all();
  const returns = db.prepare('SELECT * FROM order_returns').all();
  const searchRows = db.prepare('SELECT query, COUNT(*) AS hits, MIN(result_count) AS minResults, MAX(created_at) AS lastAt FROM search_events GROUP BY LOWER(query) ORDER BY hits DESC LIMIT 30').all();
  const zeroSearches = db.prepare('SELECT query, COUNT(*) AS hits, MAX(created_at) AS lastAt FROM search_events WHERE result_count = 0 GROUP BY LOWER(query) ORDER BY hits DESC LIMIT 20').all();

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

  // Incident center diagnostics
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
  const draftStocktakes = db.prepare("SELECT COUNT(*) AS count FROM stocktakes WHERE status = 'draft'").get().count;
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
      sqliteWal: db.prepare('PRAGMA journal_mode').get()?.journal_mode || 'unknown',
      totalOrders: orders.length,
      totalProducts: products.length,
      totalMovements: movements.length,
      checkedAt: new Date().toISOString(),
    },
  };
}

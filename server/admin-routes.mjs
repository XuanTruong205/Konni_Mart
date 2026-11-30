import { randomUUID } from 'node:crypto';
import { z } from 'zod';
import {validatePublicSetting} from './public-catalog.mjs';
import {
  ADMIN_ROLES,
  hasPermission,
  listAdminSessions,
  listAdminUsers,
  loginAdmin,
  revokeAdminSessionByPrefix,
  setAdmin,
} from './admin-auth.mjs';
import {
  defaultStoreSettings,
  getStoreSetting,
  listCategories,
  listProducts,
  listPromotions,
  recordStockMovement,
  setStoreSetting,
} from './db.mjs';
import {
  computeCustomersCrm,
  computeOverviewMetrics,
  computeReportsAndIncidents,
  maskAddress,
  maskPhone,
  parseOrders,
} from './admin-domain.mjs';

const trim = (min, max) => z.string().trim().min(min).max(max);
const shortId = (prefix) => `${prefix}-${randomUUID().slice(0, 8).toUpperCase()}`;

function csvEscape(v) {
  const s = String(v ?? '');
  return /[",\n\r]/.test(s) ? `"${s.replace(/"/g, '""')}"` : s;
}

function toCsv(headers, rows) {
  const lines = [headers.map(csvEscape).join(','), ...rows.map(r => r.map(csvEscape).join(','))];
  return `\uFEFF${lines.join('\r\n')}`;
}

import {checkReturnCapacity,requirePickingResolution} from './order-care.mjs';

export function mountAdminRoutes(app, { db, audit, changeStatus, quote }) {
  const requirePerm = (perm) => (req, res, next) => {
    if (!hasPermission(req.adminRole || 'owner', perm)) {
      return res.status(403).json({ error: 'Tài khoản không có quyền thực hiện thao tác này.' });
    }
    next();
  };

  const applyStockDelta = ({ productId, branchId = 'main', type, delta, reason, actor, unitCost = 0, refType = 'manual', refId = '' }) => {
    db.exec('BEGIN IMMEDIATE');
    try {
      const row = db.prepare('SELECT data, stock FROM products WHERE id = ?').get(productId);
      if (!row) throw Object.assign(new Error('Không tìm thấy sản phẩm.'), { status: 404 });
      const p = JSON.parse(row.data);
      const nextStock = row.stock + delta;
      if (nextStock < 0) throw Object.assign(new Error('Tồn kho sau điều chỉnh không thể âm.'), { status: 409 });
      p.stock = nextStock;
      db.prepare('UPDATE products SET data = ?, stock = ? WHERE id = ?').run(JSON.stringify(p), nextStock, productId);
      recordStockMovement(db, {
        productId,
        branchId,
        type,
        delta,
        beforeStock: row.stock,
        afterStock: nextStock,
        unitCost: unitCost || p.costPrice || 0,
        referenceType: refType,
        referenceId: refId,
        reason,
        actor,
      });
      audit(actor, `inventory.${type}`, productId, { before: row.stock, after: nextStock, delta, reason });
      db.exec('COMMIT');
      return { product: { ...p, stock: nextStock }, before: row.stock, after: nextStock };
    } catch (e) {
      db.exec('ROLLBACK');
      throw e;
    }
  };

  // --- Profile & Own Password ---
  app.get('/api/admin/me', (req, res) => {
    res.json({
      email: req.adminEmail,
      name: req.adminName || 'Quản trị viên',
      role: req.adminRole || 'owner',
    });
  });

  app.post('/api/admin/change-password', async (req, res) => {
    const { currentPassword, newPassword } = z.object({
      currentPassword: z.string().min(1).max(256),
      newPassword: z.string().min(6).max(256),
    }).strict().parse(req.body);
    const verified = await loginAdmin(db, req.adminEmail, currentPassword);
    if (!verified) return res.status(401).json({ error: 'Mật khẩu hiện tại không đúng.' });
    await setAdmin(db, req.adminEmail, newPassword, { role: req.adminRole, name: req.adminName });
    const fresh = await loginAdmin(db, req.adminEmail, newPassword, req.get('user-agent') || '');
    audit(req.adminEmail, 'admin.password_changed', req.adminEmail);
    res.json(fresh);
  });

  // --- 1. Overview & SLA ---
  app.get('/api/admin/overview', requirePerm('overview.read'), (req, res) => {
    const days = Number(req.query.days || 30);
    const granularity = String(req.query.granularity || 'day');
    res.json(computeOverviewMetrics(db, days, granularity));
  });

  // --- 2. Orders, Fulfillment, Bulk, Returns ---
  app.get('/api/admin/orders/query', requirePerm('orders.read'), (req, res) => {
    const page = Math.max(1, Number(req.query.page || 1));
    const limit = Math.min(100, Math.max(1, Number(req.query.limit || 20)));
    const status = String(req.query.status || 'all');
    const stage = String(req.query.stage || 'all');
    const area = String(req.query.area || 'all');
    const q = String(req.query.q || '').trim().toLowerCase();
    const couponOnly = req.query.coupon === '1';
    const from = String(req.query.from || '');
    const to = String(req.query.to || '');

    const all = parseOrders(db);
    const codRows = db.prepare('SELECT order_ids FROM cod_reconciliations').all();
    const reconciled = new Set();
    for (const r of codRows) {
      try { for (const id of JSON.parse(r.order_ids || '[]')) reconciled.add(id); } catch { /* ignore */ }
    }

    const maskPii = req.adminRole === 'staff_warehouse';
    const statusCounts = { all: all.length, pending: 0, confirmed: 0, shipping: 0, completed: 0, cancelled: 0 };
    for (const o of all) statusCounts[o.status] = (statusCounts[o.status] || 0) + 1;

    const filtered = all.filter(o => {
      if (status !== 'all' && o.status !== status) return false;
      if (stage !== 'all' && (o.fulfillmentStage || 'waiting_confirm') !== stage) return false;
      if (area !== 'all' && (o.deliveryArea || '') !== area) return false;
      if (couponOnly && !o.coupon) return false;
      if (from && (o.createdAt || '') < from) return false;
      if (to && (o.createdAt || '') > `${to}T23:59:59.999Z`) return false;
      if (q) {
        const hay = `${o.id} ${o.customer?.name || ''} ${o.customer?.phone || ''} ${o.deliveryArea || ''} ${o.shipperName || ''}`.toLowerCase();
        if (!hay.includes(q)) return false;
      }
      return true;
    }).map(o => ({
      ...o,
      codReconciled: reconciled.has(o.id),
      customer: maskPii
        ? { ...o.customer, phone: maskPhone(o.customer?.phone), address: maskAddress(o.customer?.address) }
        : o.customer,
    }));

    const start = (page - 1) * limit;
    res.json({
      items: filtered.slice(start, start + limit),
      total: filtered.length,
      page,
      limit,
      statusCounts,
    });
  });

  app.get('/api/admin/orders/:id', requirePerm('orders.read'), (req, res) => {
    const row = db.prepare('SELECT data FROM orders WHERE id = ?').get(req.params.id);
    if (!row) return res.status(404).json({ error: 'Không tìm thấy đơn hàng.' });
    const order = JSON.parse(row.data);
    const returns = db.prepare('SELECT * FROM order_returns WHERE order_id = ? ORDER BY created_at DESC').all(req.params.id);
    const zaloLogs = db.prepare('SELECT * FROM zalo_message_logs WHERE order_id = ? ORDER BY id DESC').all();
    const maskPii = req.adminRole === 'staff_warehouse';
    res.json({
      ...order,
      customer: maskPii
        ? { ...order.customer, phone: maskPhone(order.customer?.phone), address: maskAddress(order.customer?.address) }
        : order.customer,
      returns: returns.map(r => ({ ...r, items: JSON.parse(r.items || '[]') })),
      zaloLogs,
    });
  });

  app.patch('/api/admin/orders/:id/fulfillment', requirePerm('orders.fulfill'), (req, res) => {
    const body = z.object({
      fulfillmentStage: z.enum(['waiting_confirm', 'picking', 'packed', 'out_for_delivery', 'failed_attempt']).optional(),
      shipperName: z.string().trim().max(80).optional(),
      shipperPhone: z.string().trim().max(20).optional(),
      deliverySlot: z.string().trim().max(60).optional(),
      failedReason: z.string().trim().max(200).optional(),
      internalNote: z.string().trim().max(300).optional(),
    }).strict().parse(req.body);

    db.exec('BEGIN IMMEDIATE');
    try {
      const row = db.prepare('SELECT data FROM orders WHERE id = ?').get(req.params.id);
      if (!row) throw Object.assign(new Error('Không tìm thấy đơn hàng.'), { status: 404 });
      const order = JSON.parse(row.data);
      const before = {
        fulfillmentStage: order.fulfillmentStage || 'waiting_confirm',
        shipperName: order.shipperName || '',
        deliverySlot: order.deliverySlot || '',
      };
      if(['packed','out_for_delivery'].includes(body.fulfillmentStage))requirePickingResolution(db,order.id);
      if (body.fulfillmentStage) order.fulfillmentStage = body.fulfillmentStage;
      if (body.shipperName !== undefined) order.shipperName = body.shipperName;
      if (body.shipperPhone !== undefined) order.shipperPhone = body.shipperPhone;
      if (body.deliverySlot !== undefined) order.deliverySlot = body.deliverySlot;
      if (body.failedReason !== undefined) order.failedReason = body.failedReason;
      if (body.internalNote) {
        order.internalNotes = [...(order.internalNotes || []), { at: new Date().toISOString(), by: req.adminEmail, note: body.internalNote }];
      }
      if (body.fulfillmentStage === 'failed_attempt') {
        order.failedAttempts = (order.failedAttempts || 0) + 1;
      }
      order.updatedAt = new Date().toISOString();
      db.prepare('UPDATE orders SET data = ? WHERE id = ?').run(JSON.stringify(order), order.id);
      audit(req.adminEmail, 'order.fulfillment', order.id, {
        before,
        after: { fulfillmentStage: order.fulfillmentStage, shipperName: order.shipperName, deliverySlot: order.deliverySlot },
        failedReason: body.failedReason || '',
      });
      db.exec('COMMIT');
      res.json(order);
    } catch (e) { db.exec('ROLLBACK'); throw e; }
  });

  app.post('/api/admin/orders/bulk-status', requirePerm('orders.write'), (req, res) => {
    const { orderIds, status, reason } = z.object({
      orderIds: z.array(trim(1, 40)).min(1).max(50),
      status: z.enum(['confirmed', 'shipping', 'completed', 'cancelled']),
      reason: z.string().trim().max(300).default(''),
    }).strict().parse(req.body);
    const updated = [];
    const failed = [];
    for (const id of orderIds) {
      try {
        updated.push(changeStatus(id, status, req.adminEmail, reason).id);
      } catch (e) {
        failed.push({ id, error: e.message });
      }
    }
    res.json({ updated, failed });
  });

  app.get('/api/admin/returns', requirePerm('returns.read'), (_req, res) => {
    const rows = db.prepare('SELECT * FROM order_returns ORDER BY created_at DESC LIMIT 200').all();
    const orderMap = new Map(parseOrders(db).map(o => [o.id, o]));
    res.json(rows.map(r => {
      const o = orderMap.get(r.order_id);
      return {
        ...r,
        items: JSON.parse(r.items || '[]'),
        restock: Boolean(r.restock),
        customer_name: o?.customer?.name || 'Khách hàng',
        customer_phone: o?.customer?.phone || '',
      };
    }));
  });

  app.post('/api/admin/returns', requirePerm('returns.write'), (req, res) => {
    const body = z.object({
      orderId: trim(1, 40),
      type: z.enum(['refund', 'exchange', 'partial_refund', 'return_goods', 'compensate']),
      items: z.array(z.object({ productId: trim(1, 80), name: trim(1, 120), quantity: z.number().int().min(1).max(99) }).strict()).min(1),
      refundAmount: z.number().int().min(0).max(100000000),
      restock: z.boolean().default(false),
      reason: trim(3, 300),
      initialStatus: z.enum(['pending', 'approved']).optional(),
    }).strict().parse(req.body);

    const row = db.prepare('SELECT data FROM orders WHERE id = ?').get(body.orderId);
    if (!row) return res.status(404).json({ error: 'Không tìm thấy đơn hàng.' });
    const order = JSON.parse(row.data);
    if (body.refundAmount > order.total) return res.status(400).json({ error: 'Số tiền hoàn vượt quá tổng giá trị đơn.' });

    const id = shortId('RET');
    const now = new Date().toISOString();
    const settings = getStoreSetting(db, 'store', defaultStoreSettings.store);
    const needsApproval = !['owner', 'manager'].includes(req.adminRole) && body.refundAmount >= (settings.approvalThresholdAmount || 500000);
    const status = needsApproval ? 'pending' : (body.initialStatus || 'pending');

    db.exec('BEGIN IMMEDIATE');
    try {
      checkReturnCapacity(db,order,body.items,body.refundAmount);
      db.prepare(`INSERT INTO order_returns (id, order_id, type, items, refund_amount, restock, reason, status, created_by, resolved_by, created_at, resolved_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`)
        .run(id, body.orderId, body.type, JSON.stringify(body.items), body.refundAmount, body.restock ? 1 : 0, body.reason, status, req.adminEmail, status === 'approved' ? req.adminEmail : '', now, status === 'approved' ? now : '');
      if (status === 'approved' && body.restock) {
        for (const item of body.items) {
          const pr = db.prepare('SELECT data, stock FROM products WHERE id = ?').get(item.productId);
          if (pr) {
            const p = JSON.parse(pr.data);
            const nextStock = pr.stock + item.quantity;
            p.stock = nextStock;
            db.prepare('UPDATE products SET data = ?, stock = ? WHERE id = ?').run(JSON.stringify(p), nextStock, item.productId);
            recordStockMovement(db, { productId: item.productId, type: 'return', delta: item.quantity, beforeStock: pr.stock, afterStock: nextStock, referenceType: 'return', referenceId: id, reason: body.reason, actor: req.adminEmail });
          }
        }
      }
      if (needsApproval) {
        db.prepare('INSERT INTO approvals (id, action_type, title, payload, impact_amount, status, requested_by, created_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?)')
          .run(shortId('APR'), 'return.approve', `Duyệt đổi trả ${id} cho đơn ${body.orderId}`, JSON.stringify({ returnId: id }), body.refundAmount, 'pending', req.adminEmail, now);
      }
      audit(req.adminEmail, 'order.return_created', body.orderId, { returnId: id, refundAmount: body.refundAmount, status });
      db.exec('COMMIT');
      res.status(201).json({ id, status, needsApproval });
    } catch (e) { db.exec('ROLLBACK'); throw e; }
  });

  app.post('/api/admin/returns/bulk-review', requirePerm('approvals.review'), (req, res) => {
    const body = z.object({
      returnIds: z.array(trim(1, 40)).min(1).max(100),
      decision: z.enum(['approved', 'rejected']),
    }).strict().parse(req.body);
    const now = new Date().toISOString();
    const updated = [];
    db.exec('BEGIN IMMEDIATE');
    try {
      for (const id of body.returnIds) {
        const ret = db.prepare('SELECT * FROM order_returns WHERE id = ?').get(id);
        if (!ret || ret.status !== 'pending') continue;
        db.prepare('UPDATE order_returns SET status = ?, resolved_by = ?, resolved_at = ? WHERE id = ?')
          .run(body.decision, req.adminEmail, now, id);
        if (body.decision === 'approved' && ret.restock) {
          for (const item of JSON.parse(ret.items || '[]')) {
            const pr = db.prepare('SELECT data, stock FROM products WHERE id = ?').get(item.productId);
            if (pr) {
              const p = JSON.parse(pr.data);
              const nextStock = pr.stock + item.quantity;
              p.stock = nextStock;
              db.prepare('UPDATE products SET data = ?, stock = ? WHERE id = ?').run(JSON.stringify(p), nextStock, item.productId);
              recordStockMovement(db, { productId: item.productId, type: 'return', delta: item.quantity, beforeStock: pr.stock, afterStock: nextStock, referenceType: 'return', referenceId: id, reason: `Duyệt đổi trả ${id}`, actor: req.adminEmail });
            }
          }
        }
        audit(req.adminEmail, `order.return_${body.decision}`, ret.order_id, { returnId: id });
        updated.push(id);
      }
      db.exec('COMMIT');
      res.json({ updated });
    } catch (e) { db.exec('ROLLBACK'); throw e; }
  });

  // --- 3. Inventory Ledger, Categories, Batches, Stocktakes, Branches & Transfers ---
  app.post('/api/admin/inventory/adjust', requirePerm('inventory.write'), (req, res) => {
    const body = z.object({
      productId: trim(1, 80),
      branchId: trim(1, 40).default('main'),
      type: z.enum(['adjust', 'waste', 'import', 'return']),
      delta: z.number().int().min(-10000).max(10000).refine(v => v !== 0, 'Số lượng thay đổi phải khác 0'),
      reason: trim(3, 300),
    }).strict().parse(req.body);

    const settings = getStoreSetting(db, 'store', defaultStoreSettings.store);
    const maxDirect = settings.approvalStockDelta || 30;
    if (!['owner', 'manager'].includes(req.adminRole) && Math.abs(body.delta) >= maxDirect) {
      const aprId = shortId('APR');
      db.prepare('INSERT INTO approvals (id, action_type, title, payload, impact_amount, status, requested_by, created_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?)')
        .run(aprId, 'inventory.adjust', `Điều chỉnh kho ${body.productId} (${body.delta > 0 ? `+${body.delta}` : body.delta})`, JSON.stringify(body), Math.abs(body.delta), 'pending', req.adminEmail, new Date().toISOString());
      audit(req.adminEmail, 'approval.requested', aprId, body);
      return res.status(202).json({ approvalRequired: true, approvalId: aprId, message: 'Thao tác vượt ngưỡng đã gửi quản lý phê duyệt.' });
    }

    const result = applyStockDelta({ ...body, actor: req.adminEmail });
    res.json(result);
  });

  app.get('/api/admin/inventory/movements', requirePerm('inventory.read'), (req, res) => {
    const productId = String(req.query.productId || '');
    const type = String(req.query.type || '');
    const limit = Math.min(200, Math.max(1, Number(req.query.limit || 100)));
    const rows = db.prepare('SELECT * FROM stock_movements ORDER BY id DESC LIMIT 500').all();
    const filtered = rows.filter(r => (!productId || r.product_id === productId) && (!type || r.type === type)).slice(0, limit);
    res.json(filtered);
  });

  app.get('/api/admin/categories', requirePerm('products.read'), (_req, res) => {
    res.json(listCategories(db, true));
  });

  app.put('/api/admin/categories/:id', requirePerm('categories.write'), (req, res) => {
    const cat = z.object({
      id: z.string().regex(/^[a-z0-9-]{1,40}$/),
      name: trim(2, 60),
      subtitle: trim(2, 120),
      image: z.url().refine(v => v.startsWith('https://'), 'Ảnh phải dùng HTTPS'),
      sortOrder: z.number().int().min(0).max(999).default(0),
      active: z.boolean().default(true),
    }).strict().parse(req.body);
    if (cat.id !== req.params.id) return res.status(400).json({ error: 'Mã danh mục không khớp.' });
    db.prepare('INSERT INTO categories (id, name, subtitle, image, sort_order, active) VALUES (?, ?, ?, ?, ?, ?) ON CONFLICT(id) DO UPDATE SET name = excluded.name, subtitle = excluded.subtitle, image = excluded.image, sort_order = excluded.sort_order, active = excluded.active')
      .run(cat.id, cat.name, cat.subtitle, cat.image, cat.sortOrder, cat.active ? 1 : 0);
    audit(req.adminEmail, 'category.saved', cat.id, cat);
    res.json(cat);
  });

  app.delete('/api/admin/categories/:id', requirePerm('categories.write'), (req, res) => {
    const used = listProducts(db).some(p => p.categoryId === req.params.id);
    if (used) return res.status(409).json({ error: 'Không thể xóa danh mục đang có sản phẩm. Hãy chuyển sản phẩm hoặc tắt kích hoạt.' });
    const changes = db.prepare('DELETE FROM categories WHERE id = ?').run(req.params.id).changes;
    if (!changes) return res.status(404).json({ error: 'Không tìm thấy danh mục.' });
    audit(req.adminEmail, 'category.deleted', req.params.id);
    res.json({ deleted: true });
  });

  app.get('/api/admin/batches', requirePerm('batches.read'), (_req, res) => {
    res.json(db.prepare('SELECT * FROM inventory_batches ORDER BY expires_at ASC, created_at DESC LIMIT 200').all());
  });

  app.post('/api/admin/batches', requirePerm('batches.write'), (req, res) => {
    const body = z.object({
      productId: trim(1, 80),
      branchId: trim(1, 40).default('main'),
      batchCode: trim(2, 50),
      storageMode: z.enum(['ambient', 'chilled', 'frozen']).default('chilled'),
      receivedAt: trim(8, 30),
      expiresAt: trim(8, 30),
      qty: z.number().int().min(1).max(10000),
      costPrice: z.number().int().min(0).max(100000000).default(0),
      supplierId: z.string().trim().max(50).default(''),
      note: z.string().trim().max(200).default(''),
      syncStock: z.boolean().default(true),
    }).strict().parse(req.body);
    const id = shortId('LOT');
    const now = new Date().toISOString();
    db.exec('BEGIN IMMEDIATE');
    try {
      const pr = db.prepare('SELECT data, stock FROM products WHERE id = ?').get(body.productId);
      if (!pr) throw Object.assign(new Error('Không tìm thấy sản phẩm.'), { status: 404 });
      db.prepare(`INSERT INTO inventory_batches (id, product_id, branch_id, batch_code, storage_mode, received_at, expires_at, initial_qty, remaining_qty, cost_price, supplier_id, note, created_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`)
        .run(id, body.productId, body.branchId, body.batchCode, body.storageMode, body.receivedAt, body.expiresAt, body.qty, body.qty, body.costPrice, body.supplierId, body.note, now);
      if (body.syncStock) {
        const p = JSON.parse(pr.data);
        const nextStock = pr.stock + body.qty;
        p.stock = nextStock;
        if (body.costPrice > 0) p.costPrice = body.costPrice;
        db.prepare('UPDATE products SET data = ?, stock = ? WHERE id = ?').run(JSON.stringify(p), nextStock, body.productId);
        recordStockMovement(db, { productId: body.productId, branchId: body.branchId, type: 'import', delta: body.qty, beforeStock: pr.stock, afterStock: nextStock, unitCost: body.costPrice, referenceType: 'batch', referenceId: id, reason: `Nhập lô ${body.batchCode}`, actor: req.adminEmail });
      }
      audit(req.adminEmail, 'batch.created', id, body);
      db.exec('COMMIT');
      res.status(201).json({ id });
    } catch (e) { db.exec('ROLLBACK'); throw e; }
  });

  app.post('/api/admin/batches/:id/dispose', requirePerm('batches.write'), (req, res) => {
    const { reason } = z.object({ reason: trim(3, 200) }).strict().parse(req.body);
    db.exec('BEGIN IMMEDIATE');
    try {
      const batch = db.prepare('SELECT * FROM inventory_batches WHERE id = ?').get(req.params.id);
      if (!batch) throw Object.assign(new Error('Không tìm thấy lô hàng.'), { status: 404 });
      if (batch.remaining_qty <= 0) throw Object.assign(new Error('Lô hàng đã hết số lượng tồn.'), { status: 409 });
      const qty = batch.remaining_qty;
      db.prepare('UPDATE inventory_batches SET remaining_qty = 0, note = ? WHERE id = ?').run(`${batch.note ? `${batch.note} · ` : ''}Hủy: ${reason}`, batch.id);
      const pr = db.prepare('SELECT data, stock FROM products WHERE id = ?').get(batch.product_id);
      if (pr) {
        const deduct = Math.min(pr.stock, qty);
        if (deduct > 0) {
          const p = JSON.parse(pr.data);
          p.stock = pr.stock - deduct;
          db.prepare('UPDATE products SET data = ?, stock = ? WHERE id = ?').run(JSON.stringify(p), p.stock, batch.product_id);
          recordStockMovement(db, { productId: batch.product_id, branchId: batch.branch_id, type: 'waste', delta: -deduct, beforeStock: pr.stock, afterStock: p.stock, unitCost: batch.cost_price, referenceType: 'batch', referenceId: batch.id, reason: `Hủy lô ${batch.batch_code}: ${reason}`, actor: req.adminEmail });
        }
      }
      audit(req.adminEmail, 'batch.disposed', batch.id, { qty, reason });
      db.exec('COMMIT');
      res.json({ disposed: qty });
    } catch (e) { db.exec('ROLLBACK'); throw e; }
  });

  app.post('/api/admin/batches/:id/markdown', requirePerm('products.write'), (req, res) => {
    const { discountPercent } = z.object({ discountPercent: z.number().int().min(5).max(80) }).strict().parse(req.body);
    db.exec('BEGIN IMMEDIATE');
    try {
      const batch = db.prepare('SELECT * FROM inventory_batches WHERE id = ?').get(req.params.id);
      if (!batch) throw Object.assign(new Error('Không tìm thấy lô hàng.'), { status: 404 });
      const pr = db.prepare('SELECT data, stock FROM products WHERE id = ?').get(batch.product_id);
      if (!pr) throw Object.assign(new Error('Không tìm thấy sản phẩm.'), { status: 404 });
      const p = JSON.parse(pr.data);
      const baseOriginal = p.originalPrice > p.price ? p.originalPrice : p.price;
      const newPrice = Math.max(1000, Math.round((baseOriginal * (100 - discountPercent)) / 1000) * 1000);
      const before = { price: p.price, originalPrice: p.originalPrice };
      p.originalPrice = baseOriginal;
      p.price = newPrice;
      if (!p.tags.includes('Giá tốt dùng trong ngày')) p.tags = [...p.tags.slice(0, 4), 'Giá tốt dùng trong ngày'];
      db.prepare('UPDATE products SET data = ? WHERE id = ?').run(JSON.stringify(p), p.id);
      audit(req.adminEmail, 'batch.markdown', p.id, { batchId: batch.id, discountPercent, before, after: { price: p.price, originalPrice: p.originalPrice } });
      db.exec('COMMIT');
      res.json({ product: { ...p, stock: pr.stock }, warningBelowCost: batch.cost_price > 0 && newPrice < batch.cost_price });
    } catch (e) { db.exec('ROLLBACK'); throw e; }
  });

  app.get('/api/admin/stocktakes', requirePerm('stocktakes.read'), (_req, res) => {
    res.json(db.prepare('SELECT * FROM stocktakes ORDER BY created_at DESC LIMIT 100').all().map(s => ({ ...s, items: JSON.parse(s.items || '[]') })));
  });

  app.post('/api/admin/stocktakes', requirePerm('stocktakes.write'), (req, res) => {
    const body = z.object({
      branchId: trim(1, 40).default('main'),
      title: trim(2, 120),
      note: z.string().trim().max(300).default(''),
      items: z.array(z.object({
        productId: trim(1, 80),
        countedQty: z.number().int().min(0).max(100000),
      }).strict()).min(1),
    }).strict().parse(req.body);
    const productsMap = new Map(listProducts(db).map(p => [p.id, p]));
    let totalVariance = 0;
    let varianceValue = 0;
    const enriched = body.items.map(i => {
      const p = productsMap.get(i.productId);
      if (!p) throw Object.assign(new Error(`Sản phẩm ${i.productId} không tồn tại.`), { status: 400 });
      const variance = i.countedQty - p.stock;
      totalVariance += variance;
      varianceValue += variance * (p.costPrice || Math.round(p.price * 0.68));
      return { productId: p.id, name: p.name, systemQty: p.stock, countedQty: i.countedQty, variance };
    });
    const id = shortId('STK');
    db.prepare(`INSERT INTO stocktakes (id, branch_id, title, status, items, total_variance, variance_value, note, created_by, created_at)
      VALUES (?, ?, ?, 'draft', ?, ?, ?, ?, ?, ?)`)
      .run(id, body.branchId, body.title, JSON.stringify(enriched), totalVariance, varianceValue, body.note, req.adminEmail, new Date().toISOString());
    audit(req.adminEmail, 'stocktake.created', id, { count: enriched.length, totalVariance });
    res.status(201).json({ id, totalVariance, varianceValue });
  });

  app.post('/api/admin/stocktakes/:id/finalize', requirePerm('stocktakes.write'), (req, res) => {
    const st = db.prepare('SELECT * FROM stocktakes WHERE id = ?').get(req.params.id);
    if (!st) return res.status(404).json({ error: 'Không tìm thấy phiếu kiểm kê.' });
    if (st.status !== 'draft') return res.status(409).json({ error: 'Phiếu kiểm kê đã được chốt.' });
    const items = JSON.parse(st.items || '[]');
    const now = new Date().toISOString();
    db.exec('BEGIN IMMEDIATE');
    try {
      for (const item of items) {
        const pr = db.prepare('SELECT data, stock FROM products WHERE id = ?').get(item.productId);
        if (!pr) continue;
        const delta = item.countedQty - pr.stock;
        if (delta !== 0) {
          const p = JSON.parse(pr.data);
          p.stock = item.countedQty;
          db.prepare('UPDATE products SET data = ?, stock = ? WHERE id = ?').run(JSON.stringify(p), item.countedQty, item.productId);
          recordStockMovement(db, { productId: item.productId, branchId: st.branch_id, type: 'adjust', delta, beforeStock: pr.stock, afterStock: item.countedQty, referenceType: 'stocktake', referenceId: st.id, reason: `Chốt kiểm kê: ${st.title}`, actor: req.adminEmail });
        }
      }
      db.prepare("UPDATE stocktakes SET status = 'finalized', approved_by = ?, finalized_at = ? WHERE id = ?").run(req.adminEmail, now, st.id);
      audit(req.adminEmail, 'stocktake.finalized', st.id);
      db.exec('COMMIT');
      res.json({ finalized: true });
    } catch (e) { db.exec('ROLLBACK'); throw e; }
  });

  app.get('/api/admin/branches', requirePerm('branches.read'), (_req, res) => {
    res.json(db.prepare('SELECT * FROM branches ORDER BY is_default DESC, name ASC').all().map(b => ({ ...b, areas: JSON.parse(b.areas || '[]'), isDefault: Boolean(b.is_default), active: Boolean(b.active) })));
  });

  app.put('/api/admin/branches/:id', requirePerm('branches.write'), (req, res) => {
    const b = z.object({
      id: z.string().regex(/^[a-z0-9-]{1,40}$/),
      name: trim(2, 100),
      address: trim(5, 200),
      phone: z.string().trim().max(30).default(''),
      areas: z.array(trim(1, 60)).default([]),
      active: z.boolean().default(true),
    }).strict().parse(req.body);
    if (b.id !== req.params.id) return res.status(400).json({ error: 'Mã chi nhánh không khớp.' });
    db.prepare('INSERT INTO branches (id, name, address, phone, areas, is_default, active) VALUES (?, ?, ?, ?, ?, 0, ?) ON CONFLICT(id) DO UPDATE SET name = excluded.name, address = excluded.address, phone = excluded.phone, areas = excluded.areas, active = excluded.active')
      .run(b.id, b.name, b.address, b.phone, JSON.stringify(b.areas), b.active ? 1 : 0);
    audit(req.adminEmail, 'branch.saved', b.id, b);
    res.json(b);
  });

  app.get('/api/admin/transfers', requirePerm('branches.read'), (_req, res) => {
    res.json(db.prepare('SELECT * FROM stock_transfers ORDER BY created_at DESC LIMIT 100').all().map(t => ({ ...t, items: JSON.parse(t.items || '[]') })));
  });

  app.post('/api/admin/transfers', requirePerm('branches.write'), (req, res) => {
    const body = z.object({
      fromBranch: trim(1, 40),
      toBranch: trim(1, 40),
      items: z.array(z.object({ productId: trim(1, 80), quantity: z.number().int().min(1).max(10000) }).strict()).min(1),
      note: z.string().trim().max(200).default(''),
    }).strict().parse(req.body);
    if (body.fromBranch === body.toBranch) return res.status(400).json({ error: 'Kho xuất và kho nhận phải khác nhau.' });
    const id = shortId('TRF');
    db.prepare('INSERT INTO stock_transfers (id, from_branch, to_branch, status, items, note, created_by, created_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?)')
      .run(id, body.fromBranch, body.toBranch, 'in_transit', JSON.stringify(body.items), body.note, req.adminEmail, new Date().toISOString());
    audit(req.adminEmail, 'transfer.created', id, body);
    res.status(201).json({ id, status: 'in_transit' });
  });

  app.post('/api/admin/transfers/:id/complete', requirePerm('branches.write'), (req, res) => {
    const tr = db.prepare('SELECT * FROM stock_transfers WHERE id = ?').get(req.params.id);
    if (!tr) return res.status(404).json({ error: 'Không tìm thấy phiếu điều chuyển.' });
    if (tr.status === 'completed') return res.status(409).json({ error: 'Phiếu điều chuyển đã hoàn tất.' });
    db.prepare("UPDATE stock_transfers SET status = 'completed', completed_at = ? WHERE id = ?").run(new Date().toISOString(), tr.id);
    audit(req.adminEmail, 'transfer.completed', tr.id);
    res.json({ completed: true });
  });

  // --- 4. Suppliers & Purchase Orders ---
  app.get('/api/admin/suppliers', requirePerm('purchasing.read'), (_req, res) => {
    res.json(db.prepare('SELECT * FROM suppliers ORDER BY name ASC').all().map(s => ({ ...s, active: Boolean(s.active) })));
  });

  app.put('/api/admin/suppliers/:id', requirePerm('purchasing.write'), (req, res) => {
    const s = z.object({
      id: z.string().regex(/^[a-z0-9-]{1,40}$/),
      name: trim(2, 120),
      contactName: z.string().trim().max(80).default(''),
      phone: z.string().trim().max(30).default(''),
      email: z.string().trim().max(120).default(''),
      address: z.string().trim().max(200).default(''),
      paymentTerms: z.string().trim().max(60).default('COD'),
      active: z.boolean().default(true),
      note: z.string().trim().max(300).default(''),
    }).strict().parse(req.body);
    if (s.id !== req.params.id) return res.status(400).json({ error: 'Mã nhà cung cấp không khớp.' });
    db.prepare(`INSERT INTO suppliers (id, name, contact_name, phone, email, address, payment_terms, active, note, created_at)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      ON CONFLICT(id) DO UPDATE SET name = excluded.name, contact_name = excluded.contact_name, phone = excluded.phone, email = excluded.email, address = excluded.address, payment_terms = excluded.payment_terms, active = excluded.active, note = excluded.note`)
      .run(s.id, s.name, s.contactName, s.phone, s.email, s.address, s.paymentTerms, s.active ? 1 : 0, s.note, new Date().toISOString());
    audit(req.adminEmail, 'supplier.saved', s.id, s);
    res.json(s);
  });

  app.get('/api/admin/purchase-orders', requirePerm('purchasing.read'), (_req, res) => {
    res.json(db.prepare('SELECT * FROM purchase_orders ORDER BY created_at DESC LIMIT 150').all().map(po => ({ ...po, items: JSON.parse(po.items || '[]') })));
  });

  app.post('/api/admin/purchase-orders', requirePerm('purchasing.write'), (req, res) => {
    const body = z.object({
      supplierId: trim(1, 40),
      branchId: trim(1, 40).default('main'),
      note: z.string().trim().max(300).default(''),
      items: z.array(z.object({
        productId: trim(1, 80),
        orderedQty: z.number().int().min(1).max(10000),
        unitCost: z.number().int().min(0).max(100000000),
      }).strict()).min(1),
    }).strict().parse(req.body);
    const sup = db.prepare('SELECT id, name FROM suppliers WHERE id = ?').get(body.supplierId);
    if (!sup) return res.status(404).json({ error: 'Không tìm thấy nhà cung cấp.' });
    const prodMap = new Map(listProducts(db).map(p => [p.id, p]));
    const enriched = body.items.map(i => {
      const p = prodMap.get(i.productId);
      if (!p) throw Object.assign(new Error(`Sản phẩm ${i.productId} không tồn tại.`), { status: 400 });
      return { ...i, name: p.name, receivedQty: 0 };
    });
    const totalCost = enriched.reduce((s, i) => s + i.orderedQty * i.unitCost, 0);
    const id = shortId('PO');
    db.prepare(`INSERT INTO purchase_orders (id, supplier_id, branch_id, status, items, total_cost, paid_amount, note, created_by, created_at)
      VALUES (?, ?, ?, 'ordered', ?, ?, 0, ?, ?, ?)`)
      .run(id, body.supplierId, body.branchId, JSON.stringify(enriched), totalCost, body.note, req.adminEmail, new Date().toISOString());
    audit(req.adminEmail, 'po.created', id, { supplierId: body.supplierId, totalCost });
    res.status(201).json({ id, totalCost });
  });

  app.post('/api/admin/purchase-orders/:id/receive', requirePerm('purchasing.write'), (req, res) => {
    const body = z.object({
      receivedItems: z.array(z.object({
        productId: trim(1, 80),
        qty: z.number().int().min(0).max(10000),
        expiresAt: z.string().trim().max(30).default(''),
      }).strict()).min(1),
    }).strict().parse(req.body);

    db.exec('BEGIN IMMEDIATE');
    try {
      const po = db.prepare('SELECT * FROM purchase_orders WHERE id = ?').get(req.params.id);
      if (!po) throw Object.assign(new Error('Không tìm thấy đơn nhập hàng.'), { status: 404 });
      if (po.status === 'received') throw Object.assign(new Error('Đơn nhập hàng đã nhận đủ.'), { status: 409 });
      const items = JSON.parse(po.items || '[]');
      const now = new Date().toISOString();
      const defaultExp = new Date(Date.now() + 7 * 86400000).toISOString().slice(0, 10);

      for (const rec of body.receivedItems) {
        if (rec.qty <= 0) continue;
        const line = items.find(i => i.productId === rec.productId);
        if (!line) continue;
        line.receivedQty = (line.receivedQty || 0) + rec.qty;
        const pr = db.prepare('SELECT data, stock FROM products WHERE id = ?').get(rec.productId);
        if (pr) {
          const p = JSON.parse(pr.data);
          const nextStock = pr.stock + rec.qty;
          p.stock = nextStock;
          if (line.unitCost > 0) p.costPrice = line.unitCost;
          db.prepare('UPDATE products SET data = ?, stock = ? WHERE id = ?').run(JSON.stringify(p), nextStock, rec.productId);
          recordStockMovement(db, { productId: rec.productId, branchId: po.branch_id, type: 'import', delta: rec.qty, beforeStock: pr.stock, afterStock: nextStock, unitCost: line.unitCost, referenceType: 'po', referenceId: po.id, reason: `Nhận hàng từ ${po.id}`, actor: req.adminEmail });
          db.prepare(`INSERT INTO inventory_batches (id, product_id, branch_id, batch_code, storage_mode, received_at, expires_at, initial_qty, remaining_qty, cost_price, supplier_id, note, created_at)
            VALUES (?, ?, ?, ?, 'chilled', ?, ?, ?, ?, ?, ?, ?, ?)`)
            .run(shortId('LOT'), rec.productId, po.branch_id, `${po.id}-${rec.productId}`, now.slice(0, 10), rec.expiresAt || defaultExp, rec.qty, rec.qty, line.unitCost, po.supplier_id, `Từ ${po.id}`, now);
        }
      }
      const allDone = items.every(i => (i.receivedQty || 0) >= i.orderedQty);
      const nextStatus = allDone ? 'received' : 'partial';
      db.prepare('UPDATE purchase_orders SET status = ?, items = ?, received_at = ? WHERE id = ?').run(nextStatus, JSON.stringify(items), now, po.id);
      audit(req.adminEmail, 'po.received', po.id, { status: nextStatus });
      db.exec('COMMIT');
      res.json({ status: nextStatus, items });
    } catch (e) { db.exec('ROLLBACK'); throw e; }
  });

  app.post('/api/admin/purchase-orders/:id/pay', requirePerm('purchasing.write'), (req, res) => {
    const { amount } = z.object({ amount: z.number().int().min(1).max(1000000000) }).strict().parse(req.body);
    const po = db.prepare('SELECT * FROM purchase_orders WHERE id = ?').get(req.params.id);
    if (!po) return res.status(404).json({ error: 'Không tìm thấy đơn nhập hàng.' });
    const nextPaid = Math.min(po.total_cost, (po.paid_amount || 0) + amount);
    db.prepare('UPDATE purchase_orders SET paid_amount = ? WHERE id = ?').run(nextPaid, po.id);
    audit(req.adminEmail, 'po.paid', po.id, { amount, totalPaid: nextPaid });
    res.json({ paidAmount: nextPaid });
  });

  app.get('/api/admin/reorder-suggestions', requirePerm('purchasing.read'), (_req, res) => {
    const products = listProducts(db);
    const orders = parseOrders(db).filter(o => o.status !== 'cancelled' && Date.parse(o.createdAt) >= Date.now() - 14 * 86400000);
    const sold14 = new Map();
    for (const o of orders) for (const i of o.items || []) sold14.set(i.productId, (sold14.get(i.productId) || 0) + (i.quantity || 0));
    const list = products.map(p => {
      const qty14 = sold14.get(p.id) || 0;
      const dailyVelocity = qty14 / 14;
      const threshold = p.lowStockThreshold ?? 10;
      const target14 = Math.max(threshold * 2, Math.ceil(dailyVelocity * 14));
      const suggestedQty = Math.max(0, target14 - p.stock);
      return {
        productId: p.id,
        name: p.name,
        stock: p.stock,
        threshold,
        sold14Days: qty14,
        daysOfSupply: dailyVelocity > 0 ? Math.round((p.stock / dailyVelocity) * 10) / 10 : null,
        suggestedQty,
      };
    }).filter(s => s.stock <= s.threshold || s.suggestedQty > 0).sort((a, b) => a.stock - b.stock);
    res.json(list);
  });

  // --- 5. CRM, Tickets, Reviews, Loyalty ---
  app.get('/api/admin/customers', requirePerm('customers.read'), (req, res) => {
    const maskPii = req.adminRole === 'staff_warehouse';
    const q = String(req.query.q || '').trim().toLowerCase();
    const risk = String(req.query.risk || 'all');
    const all = computeCustomersCrm(db, { maskPii });
    const filtered = all.filter(c => {
      if (risk !== 'all' && c.riskLevel !== risk) return false;
      if (q && !`${c.name} ${c.phone} ${c.rawPhoneHash} ${c.tier}`.toLowerCase().includes(q)) return false;
      return true;
    });
    res.json(filtered);
  });

  app.put('/api/admin/customers/:phone/note', requirePerm('customers.write'), (req, res) => {
    const body = z.object({
      tags: z.array(trim(1, 30)).max(8).default([]),
      note: z.string().trim().max(500).default(''),
      riskOverride: z.enum(['', 'low', 'medium', 'high']).default(''),
    }).strict().parse(req.body);
    db.prepare(`INSERT INTO customer_notes (phone, tags, note, risk_override, updated_by, updated_at)
      VALUES (?, ?, ?, ?, ?, ?)
      ON CONFLICT(phone) DO UPDATE SET tags = excluded.tags, note = excluded.note, risk_override = excluded.risk_override, updated_by = excluded.updated_by, updated_at = excluded.updated_at`)
      .run(req.params.phone, JSON.stringify(body.tags), body.note, body.riskOverride, req.adminEmail, new Date().toISOString());
    audit(req.adminEmail, 'customer.note_saved', req.params.phone, body);
    res.json({ saved: true });
  });

  app.get('/api/admin/tickets', requirePerm('tickets.read'), (_req, res) => {
    res.json(db.prepare('SELECT * FROM support_tickets ORDER BY updated_at DESC LIMIT 150').all());
  });

  app.post('/api/admin/tickets', requirePerm('tickets.write'), (req, res) => {
    const body = z.object({
      orderId: z.string().trim().max(40).default(''),
      customerPhone: z.string().trim().max(20).default(''),
      customerName: z.string().trim().max(100).default(''),
      category: z.enum(['quality', 'delivery', 'missing_item', 'payment', 'other']).default('quality'),
      priority: z.enum(['low', 'normal', 'high', 'urgent']).default('normal'),
      subject: trim(3, 140),
      description: z.string().trim().max(1000).default(''),
      assignee: z.string().trim().max(120).default(''),
    }).strict().parse(req.body);
    const id = shortId('TKT');
    const now = new Date().toISOString();
    db.prepare(`INSERT INTO support_tickets (id, order_id, customer_phone, customer_name, category, priority, status, subject, description, assignee, resolution, created_at, updated_at)
      VALUES (?, ?, ?, ?, ?, ?, 'open', ?, ?, ?, '', ?, ?)`)
      .run(id, body.orderId, body.customerPhone, body.customerName, body.category, body.priority, body.subject, body.description, body.assignee || req.adminEmail, now, now);
    audit(req.adminEmail, 'ticket.created', id, body);
    res.status(201).json({ id });
  });

  app.patch('/api/admin/tickets/:id', requirePerm('tickets.write'), (req, res) => {
    const body = z.object({
      status: z.enum(['open', 'in_progress', 'resolved', 'closed']).optional(),
      assignee: z.string().trim().max(120).optional(),
      resolution: z.string().trim().max(500).optional(),
    }).strict().parse(req.body);
    const row = db.prepare('SELECT * FROM support_tickets WHERE id = ?').get(req.params.id);
    if (!row) return res.status(404).json({ error: 'Không tìm thấy phiếu hỗ trợ.' });
    db.prepare('UPDATE support_tickets SET status = ?, assignee = ?, resolution = ?, updated_at = ? WHERE id = ?')
      .run(body.status ?? row.status, body.assignee ?? row.assignee, body.resolution ?? row.resolution, new Date().toISOString(), row.id);
    audit(req.adminEmail, 'ticket.updated', row.id, body);
    res.json({ updated: true });
  });

  app.get('/api/admin/reviews', requirePerm('reviews.write'), (_req, res) => {
    res.json(db.prepare('SELECT * FROM product_reviews ORDER BY created_at DESC LIMIT 150').all());
  });

  app.post('/api/admin/reviews', requirePerm('reviews.write'), (req, res) => {
    const body = z.object({
      productId: trim(1, 80),
      customerName: trim(2, 80),
      rating: z.number().int().min(1).max(5),
      comment: trim(2, 500),
    }).strict().parse(req.body);
    const id = shortId('REV');
    db.prepare('INSERT INTO product_reviews (id, product_id, customer_name, rating, comment, status, created_at) VALUES (?, ?, ?, ?, ?, ?, ?)')
      .run(id, body.productId, body.customerName, body.rating, body.comment, 'approved', new Date().toISOString());
    res.status(201).json({ id });
  });

  app.patch('/api/admin/reviews/:id', requirePerm('reviews.write'), (req, res) => {
    const body = z.object({
      status: z.enum(['approved', 'hidden']).optional(),
      reply: z.string().trim().max(500).optional(),
    }).strict().parse(req.body);
    const row = db.prepare('SELECT * FROM product_reviews WHERE id = ?').get(req.params.id);
    if (!row) return res.status(404).json({ error: 'Không tìm thấy đánh giá.' });
    db.prepare('UPDATE product_reviews SET status = ?, reply = ?, replied_by = ? WHERE id = ?')
      .run(body.status ?? row.status, body.reply ?? row.reply, body.reply ? req.adminEmail : row.replied_by, row.id);
    audit(req.adminEmail, 'review.moderated', row.id, body);
    res.json({ updated: true });
  });

  app.get('/api/admin/loyalty', requirePerm('customers.read'), (_req, res) => {
    res.json({
      config: getStoreSetting(db, 'loyalty', defaultStoreSettings.loyalty),
      ledger: db.prepare('SELECT * FROM loyalty_ledger ORDER BY id DESC LIMIT 100').all(),
    });
  });

  app.put('/api/admin/loyalty/config', requirePerm('loyalty.write'), (req, res) => {
    const body = z.object({
      enabled: z.boolean(),
      earnPerAmount: z.number().int().min(1000).max(1000000),
      pointValue: z.number().int().min(1).max(10000),
      tiers: z.array(z.object({ id: trim(1, 30), name: trim(1, 50), minSpend: z.number().int().min(0), bonusRate: z.number().min(1).max(5) }).strict()).min(1),
    }).strict().parse(req.body);
    setStoreSetting(db, 'loyalty', body);
    audit(req.adminEmail, 'loyalty.config_saved', 'loyalty', body);
    res.json(body);
  });

  app.post('/api/admin/loyalty/adjust', requirePerm('loyalty.write'), (req, res) => {
    const body = z.object({
      phone: trim(9, 15),
      pointsDelta: z.number().int().min(-100000).max(100000).refine(v => v !== 0),
      reason: trim(2, 200),
    }).strict().parse(req.body);
    db.prepare('INSERT INTO loyalty_ledger (phone, points_delta, reason, actor, created_at) VALUES (?, ?, ?, ?, ?)')
      .run(body.phone, body.pointsDelta, body.reason, req.adminEmail, new Date().toISOString());
    audit(req.adminEmail, 'loyalty.adjusted', body.phone, body);
    res.status(201).json({ saved: true });
  });

  // --- 6. Growth: Promotions & Simulator ---
  app.get('/api/admin/promotions', requirePerm('promotions.read'), (_req, res) => {
    const promos = listPromotions(db, true);
    const orders = parseOrders(db).filter(o => o.status !== 'cancelled' && o.coupon);
    const counts = new Map();
    for (const o of orders) counts.set(o.coupon, (counts.get(o.coupon) || 0) + 1);
    res.json(promos.map(p => ({ ...p, usedCount: counts.get(p.code) || 0 })));
  });

  app.put('/api/admin/promotions/:code', requirePerm('promotions.write'), (req, res) => {
    const p = z.object({
      code: z.string().trim().toUpperCase().regex(/^[A-Z0-9_-]{3,30}$/),
      title: trim(3, 120),
      type: z.enum(['percent', 'fixed', 'freeship']).default('percent'),
      percent: z.number().int().min(0).max(90).default(0),
      fixedAmount: z.number().int().min(0).max(10000000).default(0),
      minimum: z.number().int().min(0).max(100000000).default(0),
      maximum: z.number().int().min(0).max(100000000).default(0),
      startsAt: z.string().trim().max(40).default(''),
      expiresAt: z.string().trim().max(40).default(''),
      maxUses: z.number().int().min(0).max(1000000).default(0),
      maxPerPhone: z.number().int().min(0).max(100).default(0),
      categoryIds: z.array(trim(1, 40)).default([]),
      active: z.boolean().default(true),
    }).strict().parse(req.body);
    if (p.code !== req.params.code.toUpperCase()) return res.status(400).json({ error: 'Mã khuyến mãi không khớp.' });
    db.prepare(`INSERT INTO promotions (code, title, type, percent, fixed_amount, minimum, maximum, starts_at, expires_at, max_uses, max_per_phone, category_ids, active, created_at)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      ON CONFLICT(code) DO UPDATE SET title = excluded.title, type = excluded.type, percent = excluded.percent, fixed_amount = excluded.fixed_amount, minimum = excluded.minimum, maximum = excluded.maximum, starts_at = excluded.starts_at, expires_at = excluded.expires_at, max_uses = excluded.max_uses, max_per_phone = excluded.max_per_phone, category_ids = excluded.category_ids, active = excluded.active`)
      .run(p.code, p.title, p.type, p.percent, p.fixedAmount, p.minimum, p.maximum, p.startsAt, p.expiresAt, p.maxUses, p.maxPerPhone, JSON.stringify(p.categoryIds), p.active ? 1 : 0, new Date().toISOString());
    audit(req.adminEmail, 'promotion.saved', p.code, p);
    res.json(p);
  });

  app.delete('/api/admin/promotions/:code', requirePerm('promotions.write'), (req, res) => {
    const changes = db.prepare('DELETE FROM promotions WHERE code = ?').run(req.params.code.toUpperCase()).changes;
    if (!changes) return res.status(404).json({ error: 'Không tìm thấy mã ưu đãi.' });
    audit(req.adminEmail, 'promotion.deleted', req.params.code.toUpperCase());
    res.json({ deleted: true });
  });

  app.post('/api/admin/promotions/simulate', requirePerm('promotions.read'), (req, res) => {
    const body = z.object({
      items: z.array(z.object({ productId: trim(1, 80), quantity: z.number().int().min(1).max(99) }).strict()).min(1),
      coupon: z.string().trim().max(30).default(''),
    }).strict().parse(req.body);
    const result = quote(db, body.items, body.coupon);
    const prodMap = new Map(listProducts(db).map(p => [p.id, p]));
    const estimatedCost = result.items.reduce((s, line) => {
      const p = prodMap.get(line.productId);
      return s + (p?.costPrice ? Number(p.costPrice) : Math.round(line.price * 0.68)) * line.quantity;
    }, 0);
    const netMargin = (result.subtotal - result.discount) - estimatedCost;
    res.json({ ...result, estimatedCost, netMargin });
  });

  // --- 7. Mini App CMS, Store Settings & Zalo Templates ---
  app.get('/api/admin/settings', requirePerm('overview.read'), (_req, res) => {
    res.json({
      store: getStoreSetting(db, 'store', defaultStoreSettings.store),
      cms: getStoreSetting(db, 'cms', defaultStoreSettings.cms),
      loyalty: getStoreSetting(db, 'loyalty', defaultStoreSettings.loyalty),
      zalo_templates: getStoreSetting(db, 'zalo_templates', defaultStoreSettings.zalo_templates),
    });
  });

  app.put('/api/admin/settings/:key', requirePerm('cms.write'), (req, res) => {
    const key = req.params.key;
    if (!['store', 'cms', 'zalo_templates'].includes(key)) return res.status(400).json({ error: 'Nhóm cấu hình không hợp lệ.' });
    const before = getStoreSetting(db, key, defaultStoreSettings[key]);
    const value=validatePublicSetting(key,req.body);
    setStoreSetting(db, key, value);
    audit(req.adminEmail, `settings.${key}`, key, { before, after: value });
    res.json(value);
  });

  app.get('/api/admin/zalo/logs', requirePerm('orders.read'), (_req, res) => {
    res.json(db.prepare('SELECT * FROM zalo_message_logs ORDER BY id DESC LIMIT 100').all());
  });

  app.post('/api/admin/zalo/send-test', requirePerm('zalo.write'), (req, res) => {
    const body = z.object({
      orderId: trim(1, 40),
      templateKey: trim(1, 50),
    }).strict().parse(req.body);
    const row = db.prepare('SELECT data FROM orders WHERE id = ?').get(body.orderId);
    if (!row) return res.status(404).json({ error: 'Không tìm thấy đơn hàng.' });
    const order = JSON.parse(row.data);
    const templates = getStoreSetting(db, 'zalo_templates', defaultStoreSettings.zalo_templates);
    const tpl = templates.find(t => t.key === body.templateKey);
    if (!tpl) return res.status(404).json({ error: 'Không tìm thấy mẫu tin nhắn.' });
    const content = tpl.template
      .replace(/\{\{orderId\}\}/g, order.id)
      .replace(/\{\{total\}\}/g, `${Number(order.total || 0).toLocaleString('vi-VN')}đ`)
      .replace(/\{\{shipper\}\}/g, order.shipperName || 'nhân viên giao hàng KONNI MART');
    db.prepare('INSERT INTO zalo_message_logs (order_id, phone, template_key, content, status, actor, created_at) VALUES (?, ?, ?, ?, ?, ?, ?)')
      .run(order.id, order.customer?.phone || '', body.templateKey, content, 'simulated_sent', req.adminEmail, new Date().toISOString());
    audit(req.adminEmail, 'zalo.template_sent', order.id, { templateKey: body.templateKey });
    res.status(201).json({ content, status: 'simulated_sent' });
  });

  // --- 8. COD Reconciliation, BI Reports & CSV Export ---
  app.get('/api/admin/cod', requirePerm('cod.read'), (_req, res) => {
    const orders = parseOrders(db).filter(o => o.status === 'completed');
    const batches = db.prepare('SELECT * FROM cod_reconciliations ORDER BY created_at DESC LIMIT 100').all()
      .map(b => ({ ...b, orderIds: JSON.parse(b.order_ids || '[]') }));
    const reconciledIds = new Set(batches.flatMap(b => b.orderIds));
    const unreconciledOrders = orders.filter(o => !reconciledIds.has(o.id));
    res.json({ unreconciledOrders, reconciliations: batches });
  });

  app.post('/api/admin/cod/reconcile', requirePerm('cod.write'), (req, res) => {
    const body = z.object({
      orderIds: z.array(trim(1, 40)).min(1).max(200),
      shipperName: z.string().trim().max(80).default(''),
      actualAmount: z.number().int().min(0).max(1000000000),
      note: z.string().trim().max(300).default(''),
    }).strict().parse(req.body);
    const existing = db.prepare('SELECT order_ids FROM cod_reconciliations').all();
    const already = new Set(existing.flatMap(r => JSON.parse(r.order_ids || '[]')));
    const orderMap = new Map(parseOrders(db).map(o => [o.id, o]));
    let expectedAmount = 0;
    for (const id of body.orderIds) {
      if (already.has(id)) return res.status(409).json({ error: `Đơn ${id} đã được đối soát trước đó.` });
      const o = orderMap.get(id);
      if (!o || o.status !== 'completed') return res.status(400).json({ error: `Đơn ${id} chưa hoàn tất, không thể đối soát.` });
      expectedAmount += o.total || 0;
    }
    const variance = body.actualAmount - expectedAmount;
    const id = shortId('COD');
    db.prepare(`INSERT INTO cod_reconciliations (id, shipper_name, order_ids, expected_amount, actual_amount, variance, note, status, actor, created_at)
      VALUES (?, ?, ?, ?, ?, ?, ?, 'closed', ?, ?)`)
      .run(id, body.shipperName, JSON.stringify(body.orderIds), expectedAmount, body.actualAmount, variance, body.note, req.adminEmail, new Date().toISOString());
    audit(req.adminEmail, 'cod.reconciled', id, { count: body.orderIds.length, expectedAmount, actualAmount: body.actualAmount, variance });
    res.status(201).json({ id, expectedAmount, actualAmount: body.actualAmount, variance });
  });

  app.get('/api/admin/reports', requirePerm('reports.read'), (_req, res) => {
    res.json(computeReportsAndIncidents(db));
  });

  app.get('/api/admin/export/:type', requirePerm('reports.read'), (req, res) => {
    const type = req.params.type;
    let csv = '';
    if (type === 'orders') {
      const orders = parseOrders(db);
      csv = toCsv(
        ['Mã đơn', 'Trạng thái', 'Khách hàng', 'SĐT', 'Khu vực', 'Shipper', 'Tạm tính', 'Giảm giá', 'Phí giao', 'Tổng COD', 'Mã ưu đãi', 'Ngày tạo'],
        orders.map(o => [o.id, o.status, o.customer?.name, o.customer?.phone, o.deliveryArea || '', o.shipperName || '', o.subtotal, o.discount, o.shipping, o.total, o.coupon, o.createdAt]),
      );
    } else if (type === 'inventory') {
      const products = listProducts(db);
      csv = toCsv(
        ['Mã SP', 'Tên sản phẩm', 'Danh mục', 'Giá bán', 'Giá vốn', 'Tồn kho', 'Trạng thái'],
        products.map(p => [p.id, p.name, p.categoryId, p.price, p.costPrice || 0, p.stock, p.active === false ? 'Ngừng bán' : 'Đang bán']),
      );
    } else if (type === 'movements') {
      const rows = db.prepare('SELECT * FROM stock_movements ORDER BY id DESC LIMIT 1000').all();
      csv = toCsv(
        ['ID', 'Mã SP', 'Loại', 'Biến động', 'Trước', 'Sau', 'Tham chiếu', 'Lý do', 'Người thực hiện', 'Thời gian'],
        rows.map(r => [r.id, r.product_id, r.type, r.delta, r.before_stock, r.after_stock, `${r.reference_type}:${r.reference_id}`, r.reason, r.actor, r.created_at]),
      );
    } else if (type === 'cod') {
      const rows = db.prepare('SELECT * FROM cod_reconciliations ORDER BY created_at DESC LIMIT 500').all();
      csv = toCsv(
        ['Mã phiếu', 'Shipper', 'Số đơn', 'Phải thu', 'Thực thu', 'Chênh lệch', 'Ghi chú', 'Người chốt', 'Ngày chốt'],
        rows.map(r => [r.id, r.shipper_name, JSON.parse(r.order_ids || '[]').length, r.expected_amount, r.actual_amount, r.variance, r.note, r.actor, r.created_at]),
      );
    } else {
      return res.status(400).json({ error: 'Loại báo cáo xuất không hợp lệ.' });
    }
    audit(req.adminEmail, 'report.exported', type);
    res.set('Content-Type', 'text/csv; charset=utf-8');
    res.set('Content-Disposition', `attachment; filename="konni-mart-${type}.csv"`);
    res.send(csv);
  });

  // --- 9. System: RBAC Users, Sessions, Approvals, Audit, Incidents & Backup ---
  app.get('/api/admin/users', requirePerm('users.read'), (_req, res) => {
    res.json(listAdminUsers(db));
  });

  app.post('/api/admin/users', async (req, res) => {
    if (req.adminRole !== 'owner') return res.status(403).json({ error: 'Chỉ Chủ cửa hàng mới được tạo hoặc chỉnh sửa nhân viên.' });
    const body = z.object({
      email: z.email().max(254),
      name: trim(2, 80),
      role: z.enum(ADMIN_ROLES),
      password: z.string().min(6).max(256),
      active: z.boolean().default(true),
    }).strict().parse(req.body);
    await setAdmin(db, body.email, body.password, { name: body.name, role: body.role, active: body.active });
    audit(req.adminEmail, 'user.created', body.email, { role: body.role, active: body.active });
    res.status(201).json({ email: body.email.toLowerCase(), name: body.name, role: body.role, active: body.active });
  });

  app.patch('/api/admin/users/:email', (req, res) => {
    if (req.adminRole !== 'owner') return res.status(403).json({ error: 'Chỉ Chủ cửa hàng mới được phân quyền nhân viên.' });
    const targetEmail = req.params.email.trim().toLowerCase();
    const body = z.object({
      name: trim(2, 80).optional(),
      role: z.enum(ADMIN_ROLES).optional(),
      active: z.boolean().optional(),
    }).strict().parse(req.body);
    if (targetEmail === req.adminEmail && body.active === false) {
      return res.status(400).json({ error: 'Không thể tự khóa tài khoản đang đăng nhập.' });
    }
    const existing = db.prepare('SELECT * FROM admin_users WHERE email = ?').get(targetEmail);
    if (!existing) return res.status(404).json({ error: 'Không tìm thấy nhân viên.' });
    const nextRole = body.role ?? existing.role;
    const nextActive = body.active === undefined ? existing.active : (body.active ? 1 : 0);
    db.prepare('UPDATE admin_users SET name = ?, role = ?, active = ? WHERE email = ?')
      .run(body.name ?? existing.name, nextRole, nextActive, targetEmail);
    if (nextActive === 0) db.prepare('DELETE FROM admin_sessions WHERE email = ?').run(targetEmail);
    audit(req.adminEmail, 'user.updated', targetEmail, { before: { role: existing.role, active: Boolean(existing.active) }, after: { role: nextRole, active: Boolean(nextActive) } });
    res.json({ updated: true });
  });

  app.get('/api/admin/sessions', requirePerm('sessions.read'), (_req, res) => {
    res.json(listAdminSessions(db));
  });

  app.delete('/api/admin/sessions/:prefix', (req, res) => {
    if (req.adminRole !== 'owner') return res.status(403).json({ error: 'Chỉ Chủ cửa hàng mới được thu hồi phiên khác.' });
    const changes = revokeAdminSessionByPrefix(db, req.params.prefix);
    audit(req.adminEmail, 'session.revoked', req.params.prefix);
    res.json({ revoked: changes });
  });

  app.get('/api/admin/approvals', requirePerm('approvals.read'), (_req, res) => {
    res.json(db.prepare('SELECT * FROM approvals ORDER BY created_at DESC LIMIT 100').all().map(a => ({ ...a, payload: JSON.parse(a.payload || '{}') })));
  });

  app.post('/api/admin/approvals/:id/review', requirePerm('approvals.review'), (req, res) => {
    const body = z.object({
      decision: z.enum(['approved', 'rejected']),
      note: z.string().trim().max(300).default(''),
    }).strict().parse(req.body);
    const apr = db.prepare('SELECT * FROM approvals WHERE id = ?').get(req.params.id);
    if (!apr) return res.status(404).json({ error: 'Không tìm thấy yêu cầu phê duyệt.' });
    if (apr.status !== 'pending') return res.status(409).json({ error: 'Yêu cầu đã được xử lý trước đó.' });
    if (apr.requested_by === req.adminEmail && req.adminRole !== 'owner') {
      return res.status(403).json({ error: 'Không thể tự phê duyệt yêu cầu do chính mình tạo.' });
    }
    const payload = JSON.parse(apr.payload || '{}');
    const now = new Date().toISOString();
    if (body.decision === 'approved') {
      if (apr.action_type === 'inventory.adjust') {
        applyStockDelta({ ...payload, actor: `${apr.requested_by} (duyệt: ${req.adminEmail})`, refType: 'approval', refId: apr.id });
      } else if (apr.action_type === 'return.approve' && payload.returnId) {
        const ret = db.prepare('SELECT * FROM order_returns WHERE id = ?').get(payload.returnId);
        if (ret && ret.status === 'pending') {
          db.prepare("UPDATE order_returns SET status = 'approved', resolved_by = ?, resolved_at = ? WHERE id = ?").run(req.adminEmail, now, ret.id);
          if (ret.restock) {
            for (const item of JSON.parse(ret.items || '[]')) {
              applyStockDelta({ productId: item.productId, type: 'return', delta: item.quantity, reason: `Duyệt đổi trả ${ret.id}`, actor: req.adminEmail, refType: 'return', refId: ret.id });
            }
          }
        }
      }
    } else if (apr.action_type === 'return.approve' && payload.returnId) {
      db.prepare("UPDATE order_returns SET status = 'rejected', resolved_by = ?, resolved_at = ? WHERE id = ?").run(req.adminEmail, now, payload.returnId);
    }
    db.prepare('UPDATE approvals SET status = ?, reviewed_by = ?, review_note = ?, reviewed_at = ? WHERE id = ?')
      .run(body.decision, req.adminEmail, body.note, now, apr.id);
    audit(req.adminEmail, `approval.${body.decision}`, apr.id, { actionType: apr.action_type, note: body.note });
    res.json({ status: body.decision });
  });

  app.get('/api/admin/audit/query', requirePerm('audit.read'), (req, res) => {
    const q = String(req.query.q || '').trim().toLowerCase();
    const actionPrefix = String(req.query.prefix || '');
    const page = Math.max(1, Number(req.query.page || 1));
    const limit = Math.min(100, Math.max(1, Number(req.query.limit || 30)));
    const rows = db.prepare('SELECT * FROM audit_log ORDER BY id DESC LIMIT 500').all().map(r => ({ ...r, detail: JSON.parse(r.detail || '{}') }));
    const filtered = rows.filter(r => {
      if (actionPrefix && !r.action.startsWith(actionPrefix)) return false;
      if (q && !`${r.actor} ${r.action} ${r.target} ${JSON.stringify(r.detail)}`.toLowerCase().includes(q)) return false;
      return true;
    });
    const start = (page - 1) * limit;
    res.json({ items: filtered.slice(start, start + limit), total: filtered.length, page, limit });
  });

  app.get('/api/admin/incidents', requirePerm('incidents.read'), (_req, res) => {
    const r = computeReportsAndIncidents(db);
    res.json({ incidents: r.incidents, health: r.health });
  });

  app.get('/api/admin/backup', (req, res) => {
    if (req.adminRole !== 'owner') return res.status(403).json({ error: 'Chỉ Chủ cửa hàng mới được tải bản sao lưu dữ liệu.' });
    const snapshot = {
      exportedAt: new Date().toISOString(),
      categories: listCategories(db, true),
      products: listProducts(db),
      promotions: listPromotions(db, true),
      orders: parseOrders(db),
      branches: db.prepare('SELECT * FROM branches').all(),
      suppliers: db.prepare('SELECT * FROM suppliers').all(),
      purchaseOrders: db.prepare('SELECT * FROM purchase_orders').all(),
      stockMovements: db.prepare('SELECT * FROM stock_movements').all(),
      codReconciliations: db.prepare('SELECT * FROM cod_reconciliations').all(),
    };
    audit(req.adminEmail, 'system.backup_exported', 'database');
    res.set('Content-Type', 'application/json; charset=utf-8');
    res.set('Content-Disposition', 'attachment; filename="konni-mart-snapshot.json"');
    res.send(JSON.stringify(snapshot, null, 2));
  });
}

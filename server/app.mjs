import express from 'express';
import { allocatePaidLines, mountOrderCare, requirePickingResolution } from './order-care.mjs';
import helmet from 'helmet';
import cors from 'cors';
import { rateLimit } from 'express-rate-limit';
import { createHash, randomBytes, randomUUID } from 'node:crypto';
import { z } from 'zod';
import { createDelivery, deliverySelectionSchema } from './delivery.mjs';
import {
  defaultStoreSettings,
  getStoreSetting,
  listCategories,
  listProducts,
  listPromotions,
  recordStockMovement,
} from './db.mjs';
import { findAdminSession, hasPermission, loginAdmin, revokeAdminSession } from './admin-auth.mjs';
import { mountAdminRoutes } from './admin-routes.mjs';
import {publicCms,publicPromotions} from './public-catalog.mjs';

const hash = value => createHash('sha256').update(value).digest('hex');
const trim = (min, max) => z.string().trim().min(min).max(max);
const orderSchema = z.object({
  items: z.array(z.object({ productId: trim(1, 80), quantity: z.number().int().min(1).max(99) }).strict()).min(1).max(50),
  customer: z.object({ name: trim(2, 100), phone: z.string().regex(/^0[35789]\d{8}$/), address: trim(10, 300), note: z.string().trim().max(500).default('') }).strict(),
  coupon: z.string().trim().max(30).default(''),
  paymentMethod: z.literal('cod'),
  expectedFingerprint: z.string().length(64).optional(),
  deliveryArea: z.string().max(100).optional(),
  delivery: deliverySelectionSchema.optional(),
}).strict();

function buildProductSchema(categoryIds) {
  return z.object({
    id: z.string().regex(/^[a-z0-9-]{1,80}$/),
    name: trim(2, 120),
    categoryId: z.string().refine(id => categoryIds.includes(id), 'Danh mục không hợp lệ'),
    price: z.number().int().min(1000).max(100000000),
    originalPrice: z.number().int().min(0).max(100000000),
    costPrice: z.number().int().min(0).max(100000000).optional(),
    lowStockThreshold: z.number().int().min(0).max(10000).optional(),
    barcode: z.string().trim().max(60).optional(),
    storageMode: z.enum(['ambient', 'chilled', 'frozen']).optional(),
    supplierId: z.string().trim().max(50).optional(),
    unit: trim(1, 40),
    image: z.url().refine(v => v.startsWith('https://'), 'Ảnh phải dùng HTTPS'),
    origin: trim(1, 100),
    tags: z.array(trim(1, 40)).max(5),
    stock: z.number().int().min(0).max(100000),
    rating: z.number().min(0).max(5),
    description: trim(10, 2000),
    active: z.boolean().default(true),
  }).strict().refine(p => p.originalPrice === 0 || p.originalPrice >= p.price, 'Giá gốc phải lớn hơn hoặc bằng giá bán');
}

export function quote(db, items, coupon = '', customerPhone = '') {
  const quantities = new Map();
  for (const item of items) quantities.set(item.productId, (quantities.get(item.productId) || 0) + item.quantity);
  const catalogue = listProducts(db);
  const availableCategories=new Set(listCategories(db,false).map(c=>c.id));
  const lines = [...quantities].map(([id, quantity]) => {
    const p = catalogue.find(p => p.id === id);
    if (!p || p.active === false || !availableCategories.has(p.categoryId)) throw Object.assign(new Error('Sản phẩm không còn bán. Vui lòng xóa khỏi giỏ.'), { status: 409 });
    if (quantity > p.stock || quantity > 99) throw Object.assign(new Error(`${p.name} chỉ còn ${p.stock} phần hoặc vượt giới hạn 99 phần.`), { status: 409 });
    return { productId: p.id, categoryId: p.categoryId, name: p.name, unit: p.unit, image: p.image, price: p.price, quantity, total: p.price * quantity };
  });
  const subtotal = lines.reduce((sum, l) => sum + l.total, 0);
  const promos = listPromotions(db, false);
  const promo = promos.find(p => p.code === coupon.toUpperCase());
  if (coupon && !promo) throw Object.assign(new Error('Mã ưu đãi không hợp lệ.'), { status: 400 });
  if (promo?.startsAt && Date.parse(promo.startsAt) > Date.now()) throw Object.assign(new Error('Mã ưu đãi chưa đến thời gian áp dụng.'), { status: 400 });
  if (promo?.expiresAt && Date.parse(promo.expiresAt) <= Date.now()) throw Object.assign(new Error('Mã ưu đãi đã hết hạn.'), { status: 400 });
  if (promo?.maxUses && db.prepare("SELECT COUNT(*) AS count FROM orders WHERE json_extract(data, '$.coupon') = ? AND json_extract(data, '$.status') != 'cancelled'").get(promo.code).count >= promo.maxUses) {
    throw Object.assign(new Error('Mã ưu đãi đã hết lượt sử dụng.'), { status: 400 });
  }
  if (promo?.maxPerPhone && customerPhone) {
    const usedByPhone = db.prepare("SELECT COUNT(*) AS count FROM orders WHERE json_extract(data, '$.coupon') = ? AND json_extract(data, '$.customer.phone') = ? AND json_extract(data, '$.status') != 'cancelled'")
      .get(promo.code, customerPhone).count;
    if (usedByPhone >= promo.maxPerPhone) throw Object.assign(new Error('Số điện thoại đã dùng hết lượt mã ưu đãi này.'), { status: 400 });
  }
  const eligibleSubtotal = promo?.categoryIds?.length
    ? lines.filter(l => promo.categoryIds.includes(l.categoryId)).reduce((s, l) => s + l.total, 0)
    : subtotal;
  if (promo && eligibleSubtotal < promo.minimum) {
    throw Object.assign(new Error(`Cần mua thêm ${(promo.minimum - eligibleSubtotal).toLocaleString('vi-VN')}đ để dùng mã ${promo.code}.`), { status: 400 });
  }

  const storeCfg = getStoreSetting(db, 'store', defaultStoreSettings.store);
  const baseShipping = storeCfg.shippingFee ?? 25000;
  const freeThreshold = storeCfg.freeShipThreshold ?? 300000;
  let shipping = subtotal >= freeThreshold ? 0 : baseShipping;
  let discount = 0;
  if (promo) {
    if (promo.type === 'freeship') {
      shipping = 0;
    } else if (promo.type === 'fixed') {
      const cap = promo.maximum > 0 ? promo.maximum : promo.fixedAmount;
      discount = Math.min(eligibleSubtotal, promo.fixedAmount, cap);
    } else {
      const raw = Math.round((eligibleSubtotal * promo.percent) / 100);
      discount = promo.maximum > 0 ? Math.min(promo.maximum, raw) : raw;
    }
  }
  const cleanLines = lines.map(({ categoryId: _c, ...rest }) => rest);
  const result = { items: cleanLines, subtotal, discount, shipping, total: Math.max(0, subtotal - discount + shipping), coupon: promo?.code || '' };
  return { ...result, fingerprint: hash(JSON.stringify(result)) };
}

export function createApp({ db, origins = ['http://localhost:5173', 'http://127.0.0.1:5173'], limits = true, deliveryAreas = [], supportPhone = '', careStage = 0, deliveryEnabled = false, deliveryNow = Date.now }) {
  const app = express();
  const delivery = createDelivery(db,{enabled:deliveryEnabled,now:deliveryNow,freeShipping:coupon=>listPromotions(db,false).some(p=>p.code===coupon&&p.type==='freeship')});
  app.disable('x-powered-by');
  app.use(helmet({ contentSecurityPolicy: { directives: {
    defaultSrc: ["'self'"], scriptSrc: ["'self'"], styleSrc: ["'self'", "'unsafe-inline'"],
    imgSrc: ["'self'", 'https://images.unsplash.com', 'data:'], connectSrc: ["'self'"],
    objectSrc: ["'none'"], frameAncestors: ["'none'"], upgradeInsecureRequests: process.env.NODE_ENV === 'production' ? [] : null,
  } } }));
  app.use(cors({ origin: (origin, done) => done(null, !origin || origins.includes(origin)), allowedHeaders: ['Content-Type', 'Authorization', 'Idempotency-Key'], methods: ['GET', 'POST', 'PUT', 'PATCH', 'DELETE', 'OPTIONS'] }));
  app.use(express.json({ limit: '64kb' }));
  app.use('/api', (_req, res, next) => { res.set('Cache-Control', 'no-store'); next(); });
  if (limits) app.use('/api', rateLimit({ windowMs: 60000, limit: 120, standardHeaders: 'draft-8', legacyHeaders: false, message: { error: 'Bạn thao tác quá nhanh. Vui lòng thử lại sau một phút.' } }));

  const session = (req, res, next) => {
    const token = req.get('Authorization')?.replace(/^Bearer /, '') || '';
    if (!/^[a-f0-9]{64}$/.test(token)) return res.status(401).json({ error: 'Phiên mua hàng không hợp lệ.' });
    const tokenHash = hash(token);
    const row = db.prepare('SELECT created_at FROM sessions WHERE token_hash = ?').get(tokenHash);
    if (!row || Date.now() - row.created_at > 30 * 86400000) return res.status(401).json({ error: 'Phiên mua hàng đã hết hạn. Vui lòng tải lại ứng dụng.' });
    req.sessionHash = tokenHash;
    next();
  };

  const admin = (req, res, next) => {
    const provided = req.get('Authorization')?.replace(/^Bearer /, '') || '';
    const account = findAdminSession(db, provided);
    if (!account) return res.status(401).json({ error: 'Phiên quản trị không hợp lệ hoặc đã hết hạn. Vui lòng đăng nhập lại.' });
    req.adminEmail = account.email;
    req.adminName = account.name;
    req.adminRole = account.role;
    req.adminToken = provided;
    next();
  };

  app.get('/api/health', (_req, res) => res.json({ status: 'ok' }));
  app.post('/api/sessions', ...(limits ? [rateLimit({ windowMs: 3600000, limit: 30, message: { error: 'Đã đạt giới hạn tạo phiên. Thử lại sau.' } })] : []), (_req, res) => {
    const token = randomBytes(32).toString('hex');
    db.prepare('INSERT INTO sessions VALUES (?, ?)').run(hash(token), Date.now());
    res.status(201).json({ token, expiresIn: 30 * 86400 });
  });

  const audit = (actor, action, target, detail = {}) => db.prepare('INSERT INTO audit_log (actor, action, target, detail, created_at) VALUES (?, ?, ?, ?, ?)').run(actor, action, target, JSON.stringify(detail), new Date().toISOString());

  mountOrderCare(app,{db,session,admin,audit,stage:careStage});
  const changeStatus = (id, status, actor, reason = '', customerOnly = false) => {
    db.exec('BEGIN IMMEDIATE');
    try {
      const row = db.prepare('SELECT data FROM orders WHERE id = ?').get(id);
      if (!row) throw Object.assign(new Error('Không tìm thấy đơn hàng.'), { status: 404 });
      const order = JSON.parse(row.data);
      if (customerOnly && order.status === 'cancelled') { db.exec('COMMIT'); return order; }
      const transitions = { pending: ['confirmed', 'cancelled'], confirmed: ['shipping', 'cancelled'], shipping: ['completed'], completed: [], cancelled: [] };
      if ((customerOnly && order.status !== 'pending') || !transitions[order.status].includes(status)) throw Object.assign(new Error('Trạng thái đơn đã thay đổi. Vui lòng tải lại đơn hàng.'), { status: 409 });
      if(status==='shipping')requirePickingResolution(db,id);
      if (status === 'cancelled') {
        delivery.release(order.id);
        for (const line of order.items) {
          const pr = db.prepare('SELECT data, stock FROM products WHERE id = ?').get(line.productId);
          if (pr) {
            const nextStock = pr.stock + line.quantity;
            const prod = JSON.parse(pr.data);
            prod.stock = nextStock;
            db.prepare('UPDATE products SET data = ?, stock = ? WHERE id = ?').run(JSON.stringify(prod), nextStock, line.productId);
            recordStockMovement(db, { productId: line.productId, type: 'cancel_return', delta: line.quantity, beforeStock: pr.stock, afterStock: nextStock, referenceType: 'order', referenceId: id, reason: reason || 'Hoàn tồn do hủy đơn', actor });
          }
        }
      }
      const time = new Date().toISOString();
      order.history = [...(order.history || [{ status: 'pending', at: order.createdAt }]), { status, at: time, actor: customerOnly ? 'customer' : 'store', ...(reason ? { reason } : {}) }];
      order.status = status;
      order.updatedAt = time;
      if (status === 'confirmed' && (!order.fulfillmentStage || order.fulfillmentStage === 'waiting_confirm')) order.fulfillmentStage = 'picking';
      if (status === 'shipping') order.fulfillmentStage = 'out_for_delivery';
      db.prepare('UPDATE orders SET data = ? WHERE id = ?').run(JSON.stringify(order), id);
      audit(actor, 'order.status', id, { status, reason });
      db.exec('COMMIT');
      return order;
    } catch (e) { db.exec('ROLLBACK'); throw e; }
  };
  app.get('/api/delivery/areas',session,(_req,res)=>res.json(delivery.areas()));
  app.post('/api/delivery/verify-address',session,(req,res)=>res.json(delivery.verify(req.body,req.sessionHash)));
  app.get('/api/delivery/slots',session,(req,res)=>res.json(delivery.slots(req.query)));

  app.get('/api/catalog', (_req, res) => {
    const storeCfg = getStoreSetting(db, 'store', defaultStoreSettings.store);
    const cmsCfg = getStoreSetting(db, 'cms', defaultStoreSettings.cms);
    const activeAreas = delivery.active()?delivery.settings().settings.areas.filter(a=>a.active).map(a=>a.name):deliveryAreas.length ? deliveryAreas : (storeCfg.deliveryAreas || []);
    const activePhone = supportPhone || storeCfg.supportPhone || '';
    res.json({
      categories: listCategories(db, false),
      products: listProducts(db),
      promotions: publicPromotions(listPromotions(db, false)),
      delivery: { areas: activeAreas, supportPhone: activePhone, shippingFee: storeCfg.shippingFee ?? 25000, freeShipThreshold: storeCfg.freeShipThreshold ?? 300000, ...(delivery.active()?{contractVersion:1}:{}) },
      storefront: publicCms(cmsCfg,storeCfg),
    });
  });

  app.post('/api/telemetry/search', (req, res) => {
    const body = z.object({ query: trim(1, 80), resultCount: z.number().int().min(0).max(1000) }).strict().parse(req.body);
    db.prepare('INSERT INTO search_events (query, result_count, source, created_at) VALUES (?, ?, ?, ?)')
      .run(body.query, body.resultCount, 'storefront', new Date().toISOString());
    res.status(204).end();
  });

  app.post('/api/checkout/quote', session, (req, res) => {
    const body = orderSchema.pick({ items: true, coupon: true, delivery: true }).parse(req.body);
    const base=quote(db, body.items, body.coupon);
    res.json(body.delivery?delivery.issueQuote(base,body.delivery,req.sessionHash):base);
  });

  app.post('/api/orders', session, (req, res) => {
    const key = req.get('Idempotency-Key');
    if (!key || !/^[a-zA-Z0-9-]{16,80}$/.test(key)) return res.status(400).json({ error: 'Thiếu mã chống tạo đơn trùng.' });
    const body = orderSchema.parse(req.body);
    const storeCfg = getStoreSetting(db, 'store', defaultStoreSettings.store);
    const activeAreas = deliveryAreas.length ? deliveryAreas : (storeCfg.deliveryAreas || []);
    db.exec('BEGIN IMMEDIATE');
    try {
      const existing = db.prepare('SELECT data FROM orders WHERE session_hash = ? AND request_key = ?').get(req.sessionHash, key);
      if (existing) { db.exec('COMMIT'); return res.json(JSON.parse(existing.data)); }
      const scheduled=!!body.delivery||delivery.active();
      if (!scheduled && activeAreas.length && !activeAreas.includes(body.deliveryArea)) throw Object.assign(new Error('Vui lòng chọn khu vực nằm trong phạm vi giao hàng.'), { status: 400 });
      const base = quote(db, body.items, body.coupon, body.customer.phone);
      const prepared=scheduled?delivery.prepareOrder(base,body,req.sessionHash):null;
      const totals=prepared?.totals||base;
      if (!scheduled && body.expectedFingerprint && body.expectedFingerprint !== totals.fingerprint) throw Object.assign(new Error('Giá hoặc thông tin đơn hàng đã thay đổi. Vui lòng kiểm tra và xác nhận lại.'), { status: 409, code: 'QUOTE_CHANGED', latestQuote: totals });
      const now = new Date().toISOString();
      const order = { id: `VN-${randomUUID().slice(0, 8).toUpperCase()}`, ...totals, ...(prepared?{delivery:prepared.snapshot}:{}), customer: prepared?{...body.customer,address:prepared.snapshot.address}:body.customer, deliveryArea: prepared?.snapshot.areaName || body.deliveryArea || '', paymentMethod: 'cod', status: 'pending', fulfillmentStage:'waiting_confirm', createdAt: now, history: [{ status: 'pending', at: now }] };
      const categories=totals.coupon?listPromotions(db,false).find(p=>p.code===totals.coupon)?.categoryIds:null;
      const eligibleIds=categories?.length?new Set(listProducts(db).filter(p=>categories.includes(p.categoryId)).map(p=>p.id)):null;
      order.paidLines=allocatePaidLines(totals.items,totals.discount,totals.items.filter(i=>!eligibleIds||eligibleIds.has(i.productId)));
      for (const line of totals.items) {
        const pr = db.prepare('SELECT data, stock FROM products WHERE id = ?').get(line.productId);
        const nextStock = pr.stock - line.quantity;
        const prod = JSON.parse(pr.data);
        prod.stock = nextStock;
        db.prepare('UPDATE products SET data = ?, stock = ? WHERE id = ?').run(JSON.stringify(prod), nextStock, line.productId);
        recordStockMovement(db, { productId: line.productId, type: 'sale', delta: -line.quantity, beforeStock: pr.stock, afterStock: nextStock, referenceType: 'order', referenceId: order.id, reason: `Khách đặt đơn ${order.id}`, actor: `guest:${req.sessionHash.slice(0, 12)}` });
      }
      db.prepare('INSERT INTO orders VALUES (?, ?, ?, ?, ?)').run(order.id, req.sessionHash, key, JSON.stringify(order), order.createdAt);
      if(prepared)delivery.reserve(order);
      audit(`guest:${req.sessionHash.slice(0, 12)}`, 'order.created', order.id);
      db.exec('COMMIT');
      res.status(201).json(order);
    } catch (e) { db.exec('ROLLBACK'); throw e; }
  });

  app.get('/api/orders', session, (req, res) => res.json(db.prepare('SELECT data FROM orders WHERE session_hash = ? ORDER BY created_at DESC').all(req.sessionHash).map(r => JSON.parse(r.data))));
  app.get('/api/order-requests/:key', session, (req, res) => {
    const row = db.prepare('SELECT data FROM orders WHERE session_hash = ? AND request_key = ?').get(req.sessionHash, req.params.key);
    res.json({ order: row ? JSON.parse(row.data) : null });
  });
  app.post('/api/orders/:id/cancel', session, (req, res) => {
    const { reason } = z.object({ reason: z.string().trim().max(300).default('') }).strict().parse(req.body);
    const row = db.prepare('SELECT id FROM orders WHERE id = ? AND session_hash = ?').get(req.params.id, req.sessionHash);
    if (!row) return res.status(404).json({ error: 'Không tìm thấy đơn hàng.' });
    res.json(changeStatus(req.params.id, 'cancelled', `guest:${req.sessionHash.slice(0, 12)}`, reason, true));
  });
  app.get('/api/orders/:id', session, (req, res) => {
    const row = db.prepare('SELECT data FROM orders WHERE id = ? AND session_hash = ?').get(req.params.id, req.sessionHash);
    return row ? res.json(JSON.parse(row.data)) : res.status(404).json({ error: 'Không tìm thấy đơn hàng.' });
  });

  app.post('/api/admin/login', ...(limits ? [rateLimit({ windowMs: 15 * 60000, limit: 8, skipSuccessfulRequests: true, message: { error: 'Đăng nhập sai quá nhiều lần. Vui lòng thử lại sau 15 phút.' } })] : []), async (req, res) => {
    const { email, password } = z.object({ email: z.email().max(254), password: z.string().min(1).max(256) }).strict().parse(req.body);
    const result = await loginAdmin(db, email, password, req.get('user-agent') || '');
    if (!result) return res.status(401).json({ error: 'Email hoặc mật khẩu không đúng.' });
    audit(result.email, 'admin.login', result.email, { role: result.role });
    res.json(result);
  });
  // Explicit protection on the delivery settings routes, before the shared Admin router.
  app.get('/api/admin/delivery/settings',admin,(req,res)=>{if(!hasPermission(req.adminRole,'cms.write'))return res.status(403).json({error:'Không có quyền xem cấu hình giao hàng.'});res.json(delivery.settings());});
  app.put('/api/admin/delivery/settings',admin,(req,res)=>{if(!hasPermission(req.adminRole,'cms.write'))return res.status(403).json({error:'Không có quyền cấu hình giao hàng.'});res.json(delivery.saveSettings(req.body,req.adminEmail,audit));});
  app.use('/api/admin', admin);
  app.post('/api/admin/logout', (req, res) => { revokeAdminSession(db, req.adminToken); audit(req.adminEmail, 'admin.logout', req.adminEmail); res.json({ success: true }); });
  app.get('/api/admin/orders', (req, res) => {
    if (!hasPermission(req.adminRole, 'orders.read')) return res.status(403).json({ error: 'Không có quyền xem đơn hàng.' });
    res.json(db.prepare('SELECT data FROM orders ORDER BY created_at DESC LIMIT 200').all().map(r => JSON.parse(r.data)));
  });
  app.get('/api/admin/audit', (req, res) => {
    if (!hasPermission(req.adminRole, 'audit.read')) return res.status(403).json({ error: 'Không có quyền xem nhật ký.' });
    res.json(db.prepare('SELECT * FROM audit_log ORDER BY id DESC LIMIT 200').all().map(r => ({ ...r, detail: JSON.parse(r.detail) })));
  });
  app.put('/api/admin/products/:id', (req, res) => {
    if (!hasPermission(req.adminRole, 'products.write')) return res.status(403).json({ error: 'Không có quyền chỉnh sửa sản phẩm.' });
    const categoryIds = listCategories(db, true).map(c => c.id);
    const p = buildProductSchema(categoryIds).parse(req.body);
    if (p.id !== req.params.id) return res.status(400).json({ error: 'Mã sản phẩm không khớp.' });
    db.exec('BEGIN IMMEDIATE');
    try {
      const existing = db.prepare('SELECT data, stock FROM products WHERE id = ?').get(p.id);
      const before = existing ? { ...JSON.parse(existing.data), stock: existing.stock } : null;
      db.prepare('INSERT INTO products VALUES (?, ?, ?) ON CONFLICT(id) DO UPDATE SET data = excluded.data, stock = excluded.stock').run(p.id, JSON.stringify(p), p.stock);
      if (existing && existing.stock !== p.stock) {
        recordStockMovement(db, { productId: p.id, type: 'adjust', delta: p.stock - existing.stock, beforeStock: existing.stock, afterStock: p.stock, unitCost: p.costPrice || 0, referenceType: 'product_edit', referenceId: p.id, reason: 'Cập nhật tồn kho từ trang sản phẩm', actor: req.adminEmail });
      }
      audit(req.adminEmail, 'product.saved', p.id, {
        price: p.price,
        stock: p.stock,
        active: p.active,
        before: before ? { price: before.price, stock: before.stock, active: before.active } : null,
        after: { price: p.price, stock: p.stock, active: p.active },
      });
      db.exec('COMMIT');
    } catch (e) { db.exec('ROLLBACK'); throw e; }
    res.json(p);
  });
  app.patch('/api/admin/orders/:id/status', (req, res) => {
    if (!hasPermission(req.adminRole, 'orders.write')) return res.status(403).json({ error: 'Không có quyền cập nhật trạng thái đơn.' });
    const { status, reason } = z.object({ status: z.enum(['confirmed', 'shipping', 'completed', 'cancelled']), reason: z.string().trim().max(300).default('') }).strict().parse(req.body);
    res.json(changeStatus(req.params.id, status, req.adminEmail, reason));
  });

  mountAdminRoutes(app, { db, audit, changeStatus, quote });

  app.use('/api', (_req, res) => res.status(404).json({ error: 'API không tồn tại.' }));
  app.use((err, _req, res, _next) => {
    if (err instanceof z.ZodError) return res.status(400).json({ error: 'Vui lòng kiểm tra thông tin đã nhập.', details: err.issues.map(i => ({ field: i.path.join('.'), message: i.message })) });
    const status = err.status >= 400 && err.status < 500 ? err.status : 500;
    if (status === 500) console.error(err);
    const code=status<500&&/^(AREA_|ADDRESS_|SLOT_|DELIVERY_|QUOTE_)[A-Z_]+$/.test(err.code||'')?err.code:undefined;
    res.status(status).json({ error: status === 500 ? 'Máy chủ gặp lỗi. Vui lòng thử lại.' : err.type === 'entity.parse.failed' ? 'Dữ liệu JSON không hợp lệ.' : err.message, ...(code?{code}:{}), ...(err.code === 'QUOTE_CHANGED' ? { latestQuote: err.latestQuote } : {}) });
  });
  return app;
}

import express from 'express';
import helmet from 'helmet';
import cors from 'cors';
import { rateLimit } from 'express-rate-limit';
import { createHash, randomBytes, randomUUID } from 'node:crypto';
import { z } from 'zod';
import {
  defaultStoreSettings,
  getStoreSetting,
  listCategories,
  listProducts,
  listPromotions,
  recordStockMovement,
} from './db.mjs';
import {
  buildAdminProofCookie,
  buildClearAdminProofCookie,
  findAdminSession,
  hasPermission,
  loginAdmin,
  revokeAdminSession,
} from './admin-auth.mjs';
import { mountAdminRoutes } from './admin-routes.mjs';
import { createDelivery, deliverySelectionSchema } from './delivery.mjs';

const hash = value => createHash('sha256').update(value).digest('hex');
const trim = (min, max) => z.string().trim().min(min).max(max);
const statusLabelsVi = { pending: 'Chờ xác nhận', confirmed: 'Đã xác nhận', shipping: 'Đang giao hàng', completed: 'Đã giao hàng', cancelled: 'Đã hủy' };
const isPromoLive = (p, nowMs = Date.now()) => (!p.startsAt || Date.parse(p.startsAt) <= nowMs) && (!p.expiresAt || Date.parse(p.expiresAt) > nowMs);
const orderRequestDigest = (b) => hash(JSON.stringify({
  items: (b.items || []).map(i => ({ productId: i.productId, quantity: i.quantity })),
  customer: b.customer,
  coupon: b.coupon || '',
  deliveryArea: b.deliveryArea || '',
  deliverySlot: b.deliverySlot || '',
  delivery: b.delivery || null,
  redeemPoints: b.redeemPoints || 0,
  paymentMethod: b.paymentMethod || 'cod',
}));
const orderSchema = z.object({
  items: z.array(z.object({ productId: trim(1, 80), quantity: z.number().int().min(1).max(99) }).strict()).min(1).max(50),
  customer: z.object({ name: trim(2, 100), phone: z.string().regex(/^0[35789]\d{8}$/), address: trim(10, 300), note: z.string().trim().max(500).default('') }).strict(),
  coupon: z.string().trim().max(30).default(''),
  paymentMethod: z.literal('cod'),
  expectedFingerprint: z.string().length(64).optional(),
  deliveryArea: z.string().max(100).optional(),
  deliverySlot: z.string().max(100).optional(),
  delivery: deliverySelectionSchema.optional(),
  redeemPoints: z.number().int().min(0).max(1000000).optional(),
}).strict();

function orderJsonExpr(db, keyPath) {
  if (db.dialect === 'postgres') {
    const parts = keyPath.split('.');
    if (parts.length === 1) return `((data::jsonb)->>'${parts[0]}')`;
    return `((data::jsonb)->'${parts[0]}'->>'${parts[1]}')`;
  }
  return `json_extract(data, '$.${keyPath}')`;
}

export async function getLoyaltyProfile(db, phone = '') {
  const cfg = await getStoreSetting(db, 'loyalty', defaultStoreSettings.loyalty);
  const tiers = [...(cfg.tiers || defaultStoreSettings.loyalty.tiers)].sort((a, b) => a.minSpend - b.minSpend);
  const cleanPhone = String(phone || '').trim();
  if (!cleanPhone) {
    return {
      enabled: Boolean(cfg.enabled),
      earnPerAmount: cfg.earnPerAmount || 10000,
      pointValue: cfg.pointValue || 100,
      tiers,
      phone: '',
      points: 0,
      totalSpent: 0,
      tier: tiers[0],
      nextTier: tiers[1] || null,
      ledger: [],
    };
  }
  const phoneExpr = orderJsonExpr(db, 'customer.phone');
  const statusExpr = orderJsonExpr(db, 'status');
  const [completedOrders, ledger, sumRow] = await Promise.all([
    db.all(`SELECT data FROM orders WHERE ${phoneExpr} = ? AND ${statusExpr} = 'completed'`, cleanPhone),
    db.all('SELECT id, phone, points_delta, reason, reference_id, created_at FROM loyalty_ledger WHERE phone = ? ORDER BY id DESC LIMIT 30', cleanPhone),
    db.get('SELECT COALESCE(SUM(points_delta), 0) AS pts FROM loyalty_ledger WHERE phone = ?', cleanPhone),
  ]);
  const totalSpent = completedOrders.reduce((s, r) => s + (Number(JSON.parse(r.data).total) || 0), 0);
  const points = Math.max(0, Number(sumRow?.pts || 0));
  let tier = tiers[0];
  let nextTier = null;
  for (let i = 0; i < tiers.length; i++) {
    if (totalSpent >= tiers[i].minSpend) {
      tier = tiers[i];
      nextTier = tiers[i + 1] || null;
    }
  }
  return {
    enabled: Boolean(cfg.enabled),
    earnPerAmount: cfg.earnPerAmount || 10000,
    pointValue: cfg.pointValue || 100,
    tiers,
    phone: cleanPhone,
    points,
    totalSpent,
    tier,
    nextTier,
    ledger,
  };
}

export async function emitZaloStatusLog(db, order, templateKey, actor) {
  const templates = (await getStoreSetting(db, 'zalo_templates', defaultStoreSettings.zalo_templates)) || [];
  const tpl = templates.find(t => t.key === templateKey && t.active !== false);
  if (!tpl) return null;
  const at = new Date().toISOString();
  const content = tpl.template
    .replace(/\{\{orderId\}\}/g, order.id)
    .replace(/\{\{total\}\}/g, `${Number(order.total || 0).toLocaleString('vi-VN')}đ`)
    .replace(/\{\{shipper\}\}/g, order.shipperName || 'nhân viên giao hàng KONNI MART');
  await db.run(
    'INSERT INTO zalo_message_logs (order_id, phone, template_key, content, status, actor, created_at) VALUES (?, ?, ?, ?, ?, ?, ?)',
    order.id, order.customer?.phone || '', templateKey, content, 'auto_sent', actor, at,
  );
  order.notifications = [...(order.notifications || []), { templateKey, content, at }];
  return content;
}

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
    updatedAt: z.string().trim().max(40).optional(),
  }).strict().refine(p => p.originalPrice === 0 || p.originalPrice >= p.price, 'Giá gốc phải lớn hơn hoặc bằng giá bán');
}

export async function quote(db, items, coupon = '', customerPhone = '', redeemPoints = 0) {
  const quantities = new Map();
  for (const item of items) quantities.set(item.productId, (quantities.get(item.productId) || 0) + item.quantity);
  const [catalogue, activeCategories, promos, storeCfg] = await Promise.all([
    listProducts(db),
    listCategories(db, false),
    listPromotions(db, false),
    getStoreSetting(db, 'store', defaultStoreSettings.store),
  ]);
  const activeCatIds = new Set(activeCategories.map(c => c.id));
  const lines = [...quantities].map(([id, quantity]) => {
    const p = catalogue.find(p => p.id === id);
    if (!p || p.active === false || !activeCatIds.has(p.categoryId)) throw Object.assign(new Error('Sản phẩm không còn bán. Vui lòng xóa khỏi giỏ.'), { status: 409 });
    if (quantity > p.stock || quantity > 99) throw Object.assign(new Error(`${p.name} chỉ còn ${p.stock} phần hoặc vượt giới hạn 99 phần.`), { status: 409 });
    return { productId: p.id, categoryId: p.categoryId, name: p.name, unit: p.unit, image: p.image, price: p.price, quantity, total: p.price * quantity };
  });
  const subtotal = lines.reduce((sum, l) => sum + l.total, 0);
  const promo = promos.find(p => p.code === coupon.toUpperCase());
  if (coupon && !promo) throw Object.assign(new Error('Mã ưu đãi không hợp lệ.'), { status: 400 });
  if (promo?.startsAt && Date.parse(promo.startsAt) > Date.now()) throw Object.assign(new Error('Mã ưu đãi chưa đến thời gian áp dụng.'), { status: 400 });
  if (promo?.expiresAt && Date.parse(promo.expiresAt) <= Date.now()) throw Object.assign(new Error('Mã ưu đãi đã hết hạn.'), { status: 400 });

  const couponExpr = orderJsonExpr(db, 'coupon');
  const statusExpr = orderJsonExpr(db, 'status');
  const phoneExpr = orderJsonExpr(db, 'customer.phone');

  if (promo?.maxUses) {
    const usedRow = await db.get(`SELECT COUNT(*) AS count FROM orders WHERE ${couponExpr} = ? AND ${statusExpr} != 'cancelled'`, promo.code);
    if (usedRow.count >= promo.maxUses) throw Object.assign(new Error('Mã ưu đãi đã hết lượt sử dụng.'), { status: 400 });
  }
  if (promo?.maxPerPhone && customerPhone) {
    const usedByPhone = (await db.get(
      `SELECT COUNT(*) AS count FROM orders WHERE ${couponExpr} = ? AND ${phoneExpr} = ? AND ${statusExpr} != 'cancelled'`,
      promo.code, customerPhone,
    )).count;
    if (usedByPhone >= promo.maxPerPhone) throw Object.assign(new Error('Số điện thoại đã dùng hết lượt mã ưu đãi này.'), { status: 400 });
  }
  const eligibleSubtotal = promo?.categoryIds?.length
    ? lines.filter(l => promo.categoryIds.includes(l.categoryId)).reduce((s, l) => s + l.total, 0)
    : subtotal;
  if (promo && eligibleSubtotal < promo.minimum) {
    throw Object.assign(new Error(`Cần mua thêm ${(promo.minimum - eligibleSubtotal).toLocaleString('vi-VN')}đ để dùng mã ${promo.code}.`), { status: 400 });
  }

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
  let pointsRedeemed = 0;
  let pointsDiscount = 0;
  if (redeemPoints > 0) {
    const profile = await getLoyaltyProfile(db, customerPhone);
    if (!profile.enabled) throw Object.assign(new Error('Chương trình tích điểm hiện đang tạm tắt.'), { status: 400 });
    if (!customerPhone) throw Object.assign(new Error('Nhập số điện thoại nhận hàng để dùng điểm thành viên.'), { status: 400 });
    if (redeemPoints > profile.points) throw Object.assign(new Error(`Bạn chỉ còn ${profile.points} điểm khả dụng.`), { status: 400 });
    const afterCoupon = Math.max(0, subtotal - discount);
    const maxPts = Math.floor(afterCoupon / profile.pointValue);
    pointsRedeemed = Math.min(redeemPoints, maxPts);
    pointsDiscount = pointsRedeemed * profile.pointValue;
  }
  const result = pointsRedeemed > 0
    ? { items: cleanLines, subtotal, discount, pointsRedeemed, pointsDiscount, shipping, total: Math.max(0, subtotal - discount - pointsDiscount + shipping), coupon: promo?.code || '' }
    : { items: cleanLines, subtotal, discount, shipping, total: Math.max(0, subtotal - discount + shipping), coupon: promo?.code || '' };
  return { ...result, fingerprint: hash(JSON.stringify(result)) };
}

function isOriginAllowed(origin, origins) {
  if (!origin) return true;
  return origins.some(rule => (rule instanceof RegExp ? rule.test(origin) : rule === origin));
}

export function createApp({ db, origins = ['http://localhost:5173', 'http://127.0.0.1:5173'], limits = true, deliveryAreas = [], supportPhone = '', trustProxy = false, deliveryEnabled = false, deliveryNow = Date.now }) {
  const delivery = createDelivery(db, {
    enabled: deliveryEnabled,
    now: deliveryNow,
    freeShipping: async (conn, code) => {
      if (!code) return false;
      const promos = await listPromotions(conn, false);
      return promos.some(p => p.code === code.toUpperCase() && p.type === 'freeship' && isPromoLive(p, deliveryNow()));
    },
  });
  const app = express();
  app.disable('x-powered-by');
  if (trustProxy) app.set('trust proxy', 1);
  app.use(helmet({
    crossOriginResourcePolicy: { policy: 'cross-origin' },
    contentSecurityPolicy: { directives: {
      defaultSrc: ["'self'"], scriptSrc: ["'self'"], styleSrc: ["'self'", "'unsafe-inline'"],
      imgSrc: ["'self'", 'https:', 'data:'], connectSrc: ["'self'"],
      objectSrc: ["'none'"], frameAncestors: ["'none'"], upgradeInsecureRequests: process.env.NODE_ENV === 'production' ? [] : null,
    } },
  }));
  app.use(cors({ origin: (origin, done) => done(null, isOriginAllowed(origin, origins)), allowedHeaders: ['Content-Type', 'Authorization', 'Idempotency-Key'], methods: ['GET', 'POST', 'PUT', 'PATCH', 'DELETE', 'OPTIONS'] }));
  app.use(express.json({ limit: '64kb' }));
  app.use('/api', (_req, res, next) => { res.set('Cache-Control', 'no-store'); next(); });
  if (limits) app.use('/api', rateLimit({ windowMs: 60000, limit: 120, standardHeaders: 'draft-8', legacyHeaders: false, message: { error: 'Bạn thao tác quá nhanh. Vui lòng thử lại sau một phút.' } }));

  const session = async (req, res, next) => {
    const token = req.get('Authorization')?.replace(/^Bearer /, '') || '';
    if (!/^[a-f0-9]{64}$/.test(token)) return res.status(401).json({ error: 'Phiên mua hàng không hợp lệ.' });
    const tokenHash = hash(token);
    const row = await db.get('SELECT created_at FROM sessions WHERE token_hash = ?', tokenHash);
    if (!row || Date.now() - row.created_at > 30 * 86400000) return res.status(401).json({ error: 'Phiên mua hàng đã hết hạn. Vui lòng tải lại ứng dụng.' });
    req.sessionHash = tokenHash;
    next();
  };

  const admin = async (req, res, next) => {
    const provided = req.get('Authorization')?.replace(/^Bearer /, '') || '';
    const account = await findAdminSession(db, provided, req.get('cookie') || '');
    if (!account) return res.status(401).json({ error: 'Phiên quản trị không hợp lệ hoặc đã hết hạn. Vui lòng đăng nhập lại.' });
    req.adminEmail = account.email;
    req.adminName = account.name;
    req.adminRole = account.role;
    req.adminToken = provided;
    next();
  };

  app.get('/api/health', (_req, res) => res.json({ status: 'ok' }));
  app.post('/api/sessions', ...(limits ? [rateLimit({ windowMs: 3600000, limit: 30, message: { error: 'Đã đạt giới hạn tạo phiên. Thử lại sau.' } })] : []), async (_req, res) => {
    const token = randomBytes(32).toString('hex');
    await db.run('INSERT INTO sessions (token_hash, created_at) VALUES (?, ?)', hash(token), Date.now());
    res.status(201).json({ token, expiresIn: 30 * 86400 });
  });

  const audit = (actor, action, target, detail = {}, conn = db) =>
    conn.run('INSERT INTO audit_log (actor, action, target, detail, created_at) VALUES (?, ?, ?, ?, ?)', actor, action, target, JSON.stringify(detail), new Date().toISOString());

  const changeStatus = async (id, status, actor, reason = '', customerOnly = false) => {
    return db.transaction(async (tx) => {
      const lock = tx.dialect === 'postgres' ? ' FOR UPDATE' : '';
      const row = await tx.get(`SELECT data FROM orders WHERE id = ?${lock}`, id);
      if (!row) throw Object.assign(new Error('Không tìm thấy đơn hàng.'), { status: 404 });
      const order = JSON.parse(row.data);
      if (customerOnly && order.status === 'cancelled') return order;
      const transitions = { pending: ['confirmed', 'cancelled'], confirmed: ['shipping', 'cancelled'], shipping: ['completed'], completed: [], cancelled: [] };
      if ((customerOnly && order.status !== 'pending') || !transitions[order.status].includes(status)) {
        const rawBy = order.updatedBy || '';
        const maskedBy = customerOnly ? (rawBy.startsWith('guest:') ? 'customer' : 'store') : rawBy;
        const byText = !customerOnly && rawBy ? ` (${rawBy})` : '';
        throw Object.assign(
          new Error(`Đơn hàng hiện đang ở trạng thái ${statusLabelsVi[order.status] || order.status}${byText}. Vui lòng tải lại đơn hàng.`),
          {
            status: 409,
            code: 'ORDER_STATUS_CHANGED',
            currentStatus: order.status,
            updatedBy: maskedBy,
            currentOrder: customerOnly
              ? { id: order.id, status: order.status, fulfillmentStage: order.fulfillmentStage, updatedAt: order.updatedAt }
              : order,
          },
        );
      }
      if (status === 'cancelled') {
        for (const line of order.items) {
          const pr = await tx.get(`SELECT data, stock FROM products WHERE id = ?${lock}`, line.productId);
          if (pr) {
            const nextStock = pr.stock + line.quantity;
            const prod = JSON.parse(pr.data);
            prod.stock = nextStock;
            await tx.run('UPDATE products SET data = ?, stock = ? WHERE id = ?', JSON.stringify(prod), nextStock, line.productId);
            await recordStockMovement(tx, { productId: line.productId, type: 'cancel_return', delta: line.quantity, beforeStock: pr.stock, afterStock: nextStock, referenceType: 'order', referenceId: id, reason: reason || 'Hoàn tồn do hủy đơn', actor });
          }
          for (const alloc of line.batchAllocations || []) {
            await tx.run('UPDATE inventory_batches SET remaining_qty = remaining_qty + ? WHERE id = ?', alloc.qty, alloc.batchId);
          }
        }
        if (order.pointsRedeemed > 0 && !order.pointsRefunded && order.customer?.phone) {
          await tx.run(
            'INSERT INTO loyalty_ledger (phone, points_delta, reason, reference_id, actor, created_at) VALUES (?, ?, ?, ?, ?, ?)',
            order.customer.phone, order.pointsRedeemed, `Hoàn điểm do hủy đơn ${id}`, id, actor, new Date().toISOString(),
          );
          order.pointsRefunded = true;
        }
        await delivery.release(tx, id);
      }
      const time = new Date().toISOString();
      order.history = [
        ...(order.history || [{ status: 'pending', at: order.createdAt }]),
        { status, at: time, actor: customerOnly ? 'customer' : 'store', ...(customerOnly ? {} : { by: actor }), ...(reason ? { reason } : {}) },
      ];
      order.status = status;
      order.updatedAt = time;
      order.updatedBy = actor;
      if (status === 'confirmed' && !order.fulfillmentStage) order.fulfillmentStage = 'picking';
      if (status === 'shipping') order.fulfillmentStage = 'out_for_delivery';
      if (status === 'completed' && !order.pointsAwarded && order.customer?.phone) {
        const profile = await getLoyaltyProfile(tx, order.customer.phone);
        if (profile.enabled && profile.earnPerAmount > 0) {
          const netGoods = Math.max(0, (order.subtotal || 0) - (order.discount || 0) - (order.pointsDiscount || 0));
          const earned = Math.floor((netGoods / profile.earnPerAmount) * (profile.tier?.bonusRate || 1));
          if (earned > 0) {
            await tx.run(
              'INSERT INTO loyalty_ledger (phone, points_delta, reason, reference_id, actor, created_at) VALUES (?, ?, ?, ?, ?, ?)',
              order.customer.phone, earned, `Tích điểm đơn hoàn tất ${id}`, id, actor, time,
            );
            order.pointsAwarded = earned;
          }
        }
      }
      const zaloKeyMap = { confirmed: 'order.confirmed', shipping: 'order.shipping', completed: 'order.completed' };
      if (zaloKeyMap[status]) await emitZaloStatusLog(tx, order, zaloKeyMap[status], actor);
      await tx.run('UPDATE orders SET data = ? WHERE id = ?', JSON.stringify(order), id);
      await audit(actor, 'order.status', id, { status, reason }, tx);
      return order;
    });
  };

  app.get('/api/catalog', async (_req, res) => {
    const [storeCfg, cmsCfg, categories, products, promotions, v1Active] = await Promise.all([
      getStoreSetting(db, 'store', defaultStoreSettings.store),
      getStoreSetting(db, 'cms', defaultStoreSettings.cms),
      listCategories(db, false),
      listProducts(db),
      listPromotions(db, false),
      delivery.isActive(),
    ]);
    const nowMs = deliveryNow();
    const livePromotions = promotions.filter(p => isPromoLive(p, nowMs));
    const activeAreas = deliveryAreas.length ? deliveryAreas : (storeCfg.deliveryAreas || []);
    const activePhone = supportPhone || storeCfg.supportPhone || '';
    res.json({
      categories,
      products,
      promotions: livePromotions,
      delivery: {
        areas: activeAreas,
        supportPhone: activePhone,
        shippingFee: storeCfg.shippingFee ?? 25000,
        freeShipThreshold: storeCfg.freeShipThreshold ?? 300000,
        slots: storeCfg.deliverySlots || [],
        ...(v1Active ? { contractVersion: 1 } : {}),
      },
      storefront: {
        storeName: storeCfg.storeName || 'KONNI MART',
        announcement: storeCfg.announcement || '',
        ...cmsCfg,
      },
    });
  });

  app.get('/api/delivery/areas', session, async (_req, res) => res.json(await delivery.areas()));
  app.post('/api/delivery/verify-address', session, async (req, res) => res.json(await delivery.verify(req.body, req.sessionHash)));
  app.get('/api/delivery/slots', session, async (req, res) => res.json(await delivery.slots(req.query)));

  app.get('/api/products/:id/reviews', async (req, res) => {
    const rows = await db.all(
      "SELECT id, product_id, customer_name, rating, comment, reply, created_at FROM product_reviews WHERE product_id = ? AND status = 'approved' ORDER BY created_at DESC LIMIT 30",
      req.params.id,
    );
    res.json(rows);
  });

  app.post('/api/products/:id/reviews', session, async (req, res) => {
    const prod = await db.get('SELECT id FROM products WHERE id = ?', req.params.id);
    if (!prod) return res.status(404).json({ error: 'Không tìm thấy sản phẩm.' });
    const body = z.object({
      customerName: trim(2, 80),
      rating: z.number().int().min(1).max(5),
      comment: trim(2, 500),
    }).strict().parse(req.body);
    const id = `REV-${randomUUID().slice(0, 8).toUpperCase()}`;
    const now = new Date().toISOString();
    await db.run(
      'INSERT INTO product_reviews (id, product_id, customer_name, rating, comment, status, created_at) VALUES (?, ?, ?, ?, ?, ?, ?)',
      id, req.params.id, body.customerName, body.rating, body.comment, 'approved', now,
    );
    res.status(201).json({ id, product_id: req.params.id, customer_name: body.customerName, rating: body.rating, comment: body.comment, reply: '', created_at: now });
  });

  app.post('/api/telemetry/search', async (req, res) => {
    const body = z.object({ query: trim(1, 80), resultCount: z.number().int().min(0).max(1000) }).strict().parse(req.body);
    await db.run(
      'INSERT INTO search_events (query, result_count, source, created_at) VALUES (?, ?, ?, ?)',
      body.query, body.resultCount, 'storefront', new Date().toISOString(),
    );
    res.status(204).end();
  });

  app.post('/api/checkout/quote', session, async (req, res) => {
    const body = z.object({
      items: orderSchema.shape.items,
      coupon: z.string().trim().max(30).default(''),
      customerPhone: z.string().trim().max(20).optional(),
      redeemPoints: z.number().int().min(0).max(1000000).optional(),
      delivery: deliverySelectionSchema.optional(),
    }).strict().parse(req.body);
    const base = await quote(db, body.items, body.coupon, body.customerPhone || '', body.redeemPoints || 0);
    if (body.delivery) {
      return res.json(await delivery.issueQuote(base, body.delivery, req.sessionHash));
    }
    res.json(base);
  });

  app.get('/api/loyalty', session, async (req, res) => {
    const queryPhone = typeof req.query.phone === 'string' ? req.query.phone.trim() : '';
    let targetPhone = /^0[35789]\d{8}$/.test(queryPhone) ? queryPhone : '';
    if (!targetPhone) {
      const latest = await db.get('SELECT data FROM orders WHERE session_hash = ? ORDER BY created_at DESC LIMIT 1', req.sessionHash);
      if (latest) targetPhone = JSON.parse(latest.data).customer?.phone || '';
    }
    res.json(await getLoyaltyProfile(db, targetPhone));
  });

  app.post('/api/orders', session, async (req, res) => {
    const key = req.get('Idempotency-Key');
    if (!key || !/^[a-zA-Z0-9-]{16,80}$/.test(key)) return res.status(400).json({ error: 'Thiếu mã chống tạo đơn trùng.' });
    const body = orderSchema.parse(req.body);
    const requestDigest = orderRequestDigest(body);
    const storeCfg = await getStoreSetting(db, 'store', defaultStoreSettings.store);
    const activeAreas = deliveryAreas.length ? deliveryAreas : (storeCfg.deliveryAreas || []);

    const { status, payload } = await db.transaction(async (tx) => {
      const lock = tx.dialect === 'postgres' ? ' FOR UPDATE' : '';
      const existing = await tx.get(`SELECT data FROM orders WHERE session_hash = ? AND request_key = ?${lock}`, req.sessionHash, key);
      if (existing) {
        const existingOrder = JSON.parse(existing.data);
        const existingDigest = existingOrder.requestDigest || orderRequestDigest(existingOrder);
        if (existingDigest !== requestDigest) {
          throw Object.assign(new Error('Mã yêu cầu đã được sử dụng cho một đơn hàng khác. Vui lòng tạo yêu cầu mới.'), {
            status: 409,
            code: 'IDEMPOTENCY_CONFLICT',
          });
        }
        return { status: 200, payload: existingOrder };
      }
      if (body.coupon) {
        await tx.get(`SELECT code FROM promotions WHERE code = ?${lock}`, body.coupon.toUpperCase());
      }
      const useV1Delivery = await delivery.isActive(tx);
      if (!useV1Delivery && body.delivery) {
        throw Object.assign(new Error('Dịch vụ giao theo khung giờ chưa được mở.'), { status: 409, code: 'DELIVERY_UNAVAILABLE' });
      }
      const baseTotals = await quote(tx, body.items, body.coupon, body.customer.phone, body.redeemPoints || 0);
      let totals = baseTotals;
      let deliverySnapshot = null;
      if (useV1Delivery) {
        const prepared = await delivery.prepareOrder(tx, baseTotals, body, req.sessionHash);
        totals = prepared.totals;
        deliverySnapshot = prepared.snapshot;
      } else {
        if (activeAreas.length && !activeAreas.includes(body.deliveryArea)) throw Object.assign(new Error('Vui lòng chọn khu vực nằm trong phạm vi giao hàng.'), { status: 400 });
        if (body.expectedFingerprint && body.expectedFingerprint !== totals.fingerprint) throw Object.assign(new Error('Giá hoặc thông tin đơn hàng đã thay đổi. Vui lòng kiểm tra và xác nhận lại.'), { status: 409, code: 'QUOTE_CHANGED', latestQuote: totals });
      }
      const now = new Date().toISOString();
      const todayIso = now.slice(0, 10);

      const phoneExpr = orderJsonExpr(tx, 'customer.phone');
      const [crmNote, prevOrderRows] = await Promise.all([
        tx.get('SELECT risk_override FROM customer_notes WHERE phone = ?', body.customer.phone),
        tx.all(`SELECT data FROM orders WHERE ${phoneExpr} = ?`, body.customer.phone),
      ]);
      const prevOrders = prevOrderRows.map(r => JSON.parse(r.data));
      const cancelledOrFailed = prevOrders.filter(o => o.status === 'cancelled' || (o.failedAttempts || 0) > 0).length;
      const autoHighRisk = prevOrders.length >= 2 && cancelledOrFailed / prevOrders.length >= 0.5;
      const isHighRisk = crmNote?.risk_override === 'high' || (crmNote?.risk_override !== 'low' && autoHighRisk);

      const enrichedItems = [];
      const stockChanges = [];
      for (const line of totals.items) {
        const pr = await tx.get(`SELECT data, stock FROM products WHERE id = ?${lock}`, line.productId);
        if (!pr) throw Object.assign(new Error(`${line.name} không còn tồn tại.`), { status: 409 });
        const nextStock = pr.stock - line.quantity;
        if (nextStock < 0) throw Object.assign(new Error(`${line.name} không đủ tồn kho.`), { status: 409 });
        const prod = JSON.parse(pr.data);
        prod.stock = nextStock;
        await tx.run('UPDATE products SET data = ?, stock = ? WHERE id = ?', JSON.stringify(prod), nextStock, line.productId);

        const batches = await tx.all(
          `SELECT id, batch_code, remaining_qty FROM inventory_batches
           WHERE product_id = ? AND remaining_qty > 0 AND (expires_at = '' OR expires_at >= ?)
           ORDER BY CASE WHEN expires_at = '' THEN '9999-12-31' ELSE expires_at END ASC, created_at ASC${lock}`,
          line.productId, todayIso,
        );
        let need = line.quantity;
        const batchAllocations = [];
        for (const b of batches) {
          if (need <= 0) break;
          const take = Math.min(need, b.remaining_qty);
          await tx.run('UPDATE inventory_batches SET remaining_qty = remaining_qty - ? WHERE id = ?', take, b.id);
          batchAllocations.push({ batchId: b.id, batchCode: b.batch_code, qty: take });
          need -= take;
        }
        enrichedItems.push(batchAllocations.length ? { ...line, batchAllocations } : line);
        stockChanges.push({ productId: line.productId, quantity: line.quantity, beforeStock: pr.stock, afterStock: nextStock });
      }

      const orderId = `VN-${randomUUID().slice(0, 8).toUpperCase()}`;
      for (const ch of stockChanges) {
        await recordStockMovement(tx, { productId: ch.productId, type: 'sale', delta: -ch.quantity, beforeStock: ch.beforeStock, afterStock: ch.afterStock, referenceType: 'order', referenceId: orderId, reason: `Khách đặt đơn ${orderId}`, actor: `guest:${req.sessionHash.slice(0, 12)}` });
      }
      if (totals.pointsRedeemed > 0) {
        await tx.run(
          'INSERT INTO loyalty_ledger (phone, points_delta, reason, reference_id, actor, created_at) VALUES (?, ?, ?, ?, ?, ?)',
          body.customer.phone, -totals.pointsRedeemed, `Đổi điểm thanh toán đơn ${orderId}`, orderId, `guest:${req.sessionHash.slice(0, 12)}`, now,
        );
      }

      const order = {
        id: orderId,
        ...totals,
        items: enrichedItems,
        customer: body.customer,
        deliveryArea: deliverySnapshot ? deliverySnapshot.areaName : (body.deliveryArea || ''),
        deliverySlot: deliverySnapshot ? `${deliverySnapshot.startsAt} → ${deliverySnapshot.endsAt}` : (body.deliverySlot || ''),
        ...(deliverySnapshot ? { delivery: deliverySnapshot } : {}),
        ...(isHighRisk ? { riskFlag: 'high_cod_risk' } : {}),
        paymentMethod: 'cod',
        status: 'pending',
        fulfillmentStage: 'waiting_confirm',
        requestDigest,
        createdAt: now,
        history: [{ status: 'pending', at: now }],
      };
      await tx.run('INSERT INTO orders (id, session_hash, request_key, data, created_at) VALUES (?, ?, ?, ?, ?)', order.id, req.sessionHash, key, JSON.stringify(order), order.createdAt);
      if (deliverySnapshot) await delivery.reserve(tx, order);
      await audit(`guest:${req.sessionHash.slice(0, 12)}`, 'order.created', order.id, isHighRisk ? { riskFlag: 'high_cod_risk' } : {}, tx);
      return { status: 201, payload: order };
    });
    res.status(status).json(payload);
  });

  app.get('/api/orders', session, async (req, res) => {
    const rows = await db.all('SELECT data FROM orders WHERE session_hash = ? ORDER BY created_at DESC, id DESC', req.sessionHash);
    res.json(rows.map(r => JSON.parse(r.data)));
  });
  app.get('/api/order-requests/:key', session, async (req, res) => {
    const row = await db.get('SELECT data FROM orders WHERE session_hash = ? AND request_key = ?', req.sessionHash, req.params.key);
    res.json({ order: row ? JSON.parse(row.data) : null });
  });
  app.post('/api/orders/:id/cancel', session, async (req, res) => {
    const { reason } = z.object({ reason: z.string().trim().max(300).default('') }).strict().parse(req.body);
    const row = await db.get('SELECT id FROM orders WHERE id = ? AND session_hash = ?', req.params.id, req.sessionHash);
    if (!row) return res.status(404).json({ error: 'Không tìm thấy đơn hàng.' });
    res.json(await changeStatus(req.params.id, 'cancelled', `guest:${req.sessionHash.slice(0, 12)}`, reason, true));
  });
  app.get('/api/orders/:id', session, async (req, res) => {
    const row = await db.get('SELECT data FROM orders WHERE id = ? AND session_hash = ?', req.params.id, req.sessionHash);
    return row ? res.json(JSON.parse(row.data)) : res.status(404).json({ error: 'Không tìm thấy đơn hàng.' });
  });

  app.get('/api/orders/:id/support', session, async (req, res) => {
    const row = await db.get('SELECT id FROM orders WHERE id = ? AND session_hash = ?', req.params.id, req.sessionHash);
    if (!row) return res.status(404).json({ error: 'Không tìm thấy đơn hàng.' });
    const [returns, tickets] = await Promise.all([
      db.all('SELECT id, order_id, type, refund_amount, reason, status, created_at, resolved_at FROM order_returns WHERE order_id = ? ORDER BY created_at DESC', req.params.id),
      db.all('SELECT id, order_id, category, priority, status, subject, description, resolution, created_at, updated_at FROM support_tickets WHERE order_id = ? ORDER BY created_at DESC', req.params.id),
    ]);
    res.json({ returns, tickets });
  });

  app.post('/api/orders/:id/returns', session, async (req, res) => {
    const row = await db.get('SELECT data FROM orders WHERE id = ? AND session_hash = ?', req.params.id, req.sessionHash);
    if (!row) return res.status(404).json({ error: 'Không tìm thấy đơn hàng.' });
    const order = JSON.parse(row.data);
    if (order.status === 'cancelled') return res.status(400).json({ error: 'Đơn đã hủy không thể tạo phiếu đổi trả.' });
    const body = z.object({
      type: z.enum(['refund', 'exchange']).default('exchange'),
      reason: trim(3, 300),
    }).strict().parse(req.body);
    const existingPending = await db.get("SELECT id FROM order_returns WHERE order_id = ? AND status = 'pending'", order.id);
    if (existingPending) return res.status(409).json({ error: 'Đơn hàng này đang có yêu cầu đổi trả chờ cửa hàng duyệt.' });
    const id = `RT-${randomUUID().slice(0, 6).toUpperCase()}`;
    const now = new Date().toISOString();
    const refundAmount = body.type === 'refund' ? order.total : 0;
    const items = (order.items || []).map(i => ({ productId: i.productId, name: i.name, quantity: i.quantity }));
    await db.run(
      `INSERT INTO order_returns (id, order_id, type, items, refund_amount, restock, reason, status, created_by, created_at)
       VALUES (?, ?, ?, ?, ?, 1, ?, 'pending', ?, ?)`,
      id, order.id, body.type, JSON.stringify(items), refundAmount, body.reason, `Khách: ${order.customer?.name || 'App'}`, now,
    );
    await audit(`guest:${req.sessionHash.slice(0, 12)}`, 'return.requested', id, { orderId: order.id, type: body.type });
    res.status(201).json({ id, status: 'pending' });
  });

  app.post('/api/orders/:id/tickets', session, async (req, res) => {
    const row = await db.get('SELECT data FROM orders WHERE id = ? AND session_hash = ?', req.params.id, req.sessionHash);
    if (!row) return res.status(404).json({ error: 'Không tìm thấy đơn hàng.' });
    const order = JSON.parse(row.data);
    const body = z.object({
      category: z.enum(['quality', 'delivery', 'missing_item', 'payment']).default('quality'),
      subject: trim(3, 140),
      description: trim(3, 500),
    }).strict().parse(req.body);
    const id = `TKT-${randomUUID().slice(0, 6).toUpperCase()}`;
    const now = new Date().toISOString();
    await db.run(
      `INSERT INTO support_tickets (id, order_id, customer_phone, customer_name, category, priority, status, subject, description, created_at, updated_at)
       VALUES (?, ?, ?, ?, ?, 'high', 'open', ?, ?, ?, ?)`,
      id, order.id, order.customer?.phone || '', order.customer?.name || '', body.category, body.subject, body.description, now, now,
    );
    await audit(`guest:${req.sessionHash.slice(0, 12)}`, 'ticket.created_by_customer', id, { orderId: order.id, category: body.category });
    res.status(201).json({ id, status: 'open' });
  });

  app.post('/api/admin/login', ...(limits ? [rateLimit({ windowMs: 15 * 60000, limit: 8, skipSuccessfulRequests: true, message: { error: 'Đăng nhập sai quá nhiều lần. Vui lòng thử lại sau 15 phút.' } })] : []), async (req, res) => {
    const { email, password } = z.object({ email: z.email().max(254), password: z.string().min(1).max(256) }).strict().parse(req.body);
    const result = await loginAdmin(db, email, password, req.get('user-agent') || '');
    if (!result) return res.status(401).json({ error: 'Email hoặc mật khẩu không đúng.' });
    await audit(result.email, 'admin.login', result.email, { role: result.role });
    const proofCookie = buildAdminProofCookie(req, result);
    if (proofCookie) res.setHeader('Set-Cookie', proofCookie);
    res.json(result);
  });

  app.use('/api/admin', admin);
  app.post('/api/admin/logout', async (req, res) => {
    await revokeAdminSession(db, req.adminToken);
    await audit(req.adminEmail, 'admin.logout', req.adminEmail);
    res.setHeader('Set-Cookie', buildClearAdminProofCookie(req));
    res.json({ success: true });
  });
  app.get('/api/admin/orders', async (req, res) => {
    if (!hasPermission(req.adminRole, 'orders.read')) return res.status(403).json({ error: 'Không có quyền xem đơn hàng.' });
    const rows = await db.all('SELECT data FROM orders ORDER BY created_at DESC, id DESC LIMIT 200');
    res.json(rows.map(r => JSON.parse(r.data)));
  });
  app.get('/api/admin/audit', async (req, res) => {
    if (!hasPermission(req.adminRole, 'audit.read')) return res.status(403).json({ error: 'Không có quyền xem nhật ký.' });
    const rows = await db.all('SELECT * FROM audit_log ORDER BY id DESC LIMIT 200');
    res.json(rows.map(r => ({ ...r, detail: JSON.parse(r.detail) })));
  });
  app.put('/api/admin/products/:id', async (req, res) => {
    if (!hasPermission(req.adminRole, 'products.write')) return res.status(403).json({ error: 'Không có quyền chỉnh sửa sản phẩm.' });
    const categoryIds = (await listCategories(db, true)).map(c => c.id);
    const p = buildProductSchema(categoryIds).parse(req.body);
    if (p.id !== req.params.id) return res.status(400).json({ error: 'Mã sản phẩm không khớp.' });
    const expectedUpdatedAt = req.get('X-Expected-Updated-At') || '';
    const saved = { ...p, updatedAt: new Date().toISOString() };
    await db.transaction(async (tx) => {
      const lock = tx.dialect === 'postgres' ? ' FOR UPDATE' : '';
      const existing = await tx.get(`SELECT data, stock FROM products WHERE id = ?${lock}`, p.id);
      const before = existing ? { ...JSON.parse(existing.data), stock: existing.stock } : null;
      if (expectedUpdatedAt && before?.updatedAt && before.updatedAt !== expectedUpdatedAt) {
        throw Object.assign(new Error('Sản phẩm vừa được quản trị viên khác chỉnh sửa. Vui lòng tải lại trước khi lưu.'), {
          status: 409,
          code: 'PRODUCT_CONFLICT',
        });
      }
      await tx.run(
        'INSERT INTO products (id, data, stock) VALUES (?, ?, ?) ON CONFLICT(id) DO UPDATE SET data = excluded.data, stock = excluded.stock',
        saved.id, JSON.stringify(saved), saved.stock,
      );
      if (existing && existing.stock !== saved.stock) {
        await recordStockMovement(tx, { productId: saved.id, type: 'adjust', delta: saved.stock - existing.stock, beforeStock: existing.stock, afterStock: saved.stock, unitCost: saved.costPrice || 0, referenceType: 'product_edit', referenceId: saved.id, reason: 'Cập nhật tồn kho từ trang sản phẩm', actor: req.adminEmail });
      }
      await audit(req.adminEmail, 'product.saved', saved.id, {
        price: saved.price,
        stock: saved.stock,
        active: saved.active,
        before: before ? { price: before.price, stock: before.stock, active: before.active } : null,
        after: { price: saved.price, stock: saved.stock, active: saved.active },
      }, tx);
    });
    res.json(saved);
  });
  app.patch('/api/admin/orders/:id/status', async (req, res) => {
    if (!hasPermission(req.adminRole, 'orders.write')) return res.status(403).json({ error: 'Không có quyền cập nhật trạng thái đơn.' });
    const { status, reason } = z.object({ status: z.enum(['confirmed', 'shipping', 'completed', 'cancelled']), reason: z.string().trim().max(300).default('') }).strict().parse(req.body);
    res.json(await changeStatus(req.params.id, status, req.adminEmail, reason));
  });

  mountAdminRoutes(app, { db, audit, changeStatus, quote, emitZaloStatusLog, delivery });

  app.use('/api', (_req, res) => res.status(404).json({ error: 'API không tồn tại.' }));
  app.use((err, _req, res, _next) => {
    if (err instanceof z.ZodError) return res.status(400).json({ error: 'Vui lòng kiểm tra thông tin đã nhập.', details: err.issues.map(i => ({ field: i.path.join('.'), message: i.message })) });
    const status = err.status >= 400 && err.status < 500 ? err.status : 500;
    if (status === 500) console.error(err);
    res.status(status).json({
      error: status === 500 ? 'Máy chủ gặp lỗi. Vui lòng thử lại.' : err.type === 'entity.parse.failed' ? 'Dữ liệu JSON không hợp lệ.' : err.message,
      ...(err.code ? { code: err.code } : {}),
      ...(err.code === 'QUOTE_CHANGED' ? { latestQuote: err.latestQuote } : {}),
      ...(err.code === 'ORDER_STATUS_CHANGED' ? { currentStatus: err.currentStatus, updatedBy: err.updatedBy || '', currentOrder: err.currentOrder } : {}),
    });
  });
  return app;
}

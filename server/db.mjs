import { DatabaseSync } from 'node:sqlite';
import { mkdirSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { categories as defaultCategories, products as defaultProducts, promotions as defaultPromotions } from './catalog.mjs';

function ensureColumns(db, table, columns) {
  const existing = new Set(db.prepare(`PRAGMA table_info(${table})`).all().map(c => c.name));
  for (const [name, ddl] of columns) {
    if (!existing.has(name)) db.exec(`ALTER TABLE ${table} ADD COLUMN ${name} ${ddl}`);
  }
}

export const defaultStoreSettings = {
  store: {
    storeName: 'KONNI MART',
    announcement: 'Tươi từ vườn · Lành đến nhà',
    supportPhone: '',
    shippingFee: 25000,
    freeShipThreshold: 300000,
    deliveryAreas: [],
    deliverySlots: [
      { id: 'morning', label: 'Sáng (08:00 - 11:00)', capacity: 40, active: true },
      { id: 'afternoon', label: 'Chiều (14:00 - 17:00)', capacity: 40, active: true },
      { id: 'evening', label: 'Tối (18:00 - 21:00)', capacity: 30, active: true },
    ],
    slaPendingMinutes: 15,
    slaDeliveryHours: 4,
    approvalThresholdAmount: 500000,
    approvalStockDelta: 30,
  },
  cms: {
    heroEyebrow: 'CHỌN TƯƠI. SỐNG LÀNH.',
    heroTitle: 'Mang cả khu vườn về căn bếp nhỏ.',
    heroSubtitle: 'Rau củ đúng mùa, thực phẩm chọn lọc. Một giỏ tươi ngon cho cả nhà.',
    banners: [
      { id: 'hero-main', title: 'Rau củ tươi mỗi ngày', image: 'https://images.unsplash.com/photo-1542838132-92c53300491e?auto=format&fit=crop&w=1400&q=85', target: 'vegetables', active: true },
      { id: 'side-fruit', title: 'Trái cây tươi theo mùa', image: 'https://images.unsplash.com/photo-1619566636858-adf3ef46400b?auto=format&fit=crop&w=600&q=85', target: 'fruits', active: true },
    ],
    blocks: [
      { id: 'hero', label: 'Banner chính & Ưu đãi', visible: true, order: 1 },
      { id: 'benefits', label: 'Cam kết cửa hàng', visible: true, order: 2 },
      { id: 'categories', label: 'Danh mục nổi bật', visible: true, order: 3 },
      { id: 'sale', label: 'Sản phẩm đang giảm giá', visible: true, order: 4 },
      { id: 'featured', label: 'Gợi ý cho bếp nhà', visible: true, order: 5 },
    ],
    featuredProductIds: ['salmon', 'milk', 'bread', 'juice'],
    deliveryPolicyNote: '25.000đ cho đơn dưới 300.000đ. Miễn phí giao hàng từ 300.000đ.',
    privacyPolicyNote: 'Đơn hàng gắn với phiên trên thiết bị; thông tin nhận hàng chỉ dùng để xử lý giao nhận.',
  },
  loyalty: {
    enabled: true,
    earnPerAmount: 10000,
    pointValue: 100,
    tiers: [
      { id: 'member', name: 'Thành viên', minSpend: 0, bonusRate: 1 },
      { id: 'silver', name: 'Bạc', minSpend: 1000000, bonusRate: 1.2 },
      { id: 'gold', name: 'Vàng', minSpend: 3000000, bonusRate: 1.5 },
      { id: 'vip', name: 'VIP Vườn Nhà', minSpend: 7000000, bonusRate: 2 },
    ],
  },
  zalo_templates: [
    { key: 'order.confirmed', name: 'Xác nhận đơn hàng', template: 'KONNI MART đã xác nhận đơn {{orderId}} trị giá {{total}}. Đơn đang được soạn tươi gửi bạn.', active: true },
    { key: 'order.shipping', name: 'Đang giao hàng', template: 'Đơn {{orderId}} đang trên đường giao tới bạn. Shipper {{shipper}} sẽ liên hệ trước khi đến.', active: true },
    { key: 'order.completed', name: 'Giao thành công', template: 'Cảm ơn bạn đã mua sắm tại KONNI MART! Đơn {{orderId}} đã giao thành công.', active: true },
    { key: 'order.failed', name: 'Giao chưa thành công', template: 'KONNI MART chưa liên hệ được để giao đơn {{orderId}}. Vui lòng phản hồi để hẹn lại giờ giao.', active: true },
  ],
};

export function openDatabase(path = './data/store.sqlite') {
  if (path !== ':memory:') mkdirSync(dirname(resolve(path)), { recursive: true });
  const db = new DatabaseSync(path);
  const existingTables=new Set(db.prepare("SELECT name FROM sqlite_master WHERE type='table'").all().map(row=>row.name));
  db.exec(`PRAGMA foreign_keys = ON; PRAGMA journal_mode = WAL; PRAGMA busy_timeout = 5000;
    CREATE TABLE IF NOT EXISTS products (id TEXT PRIMARY KEY, data TEXT NOT NULL, stock INTEGER NOT NULL CHECK(stock >= 0));
    CREATE TABLE IF NOT EXISTS sessions (token_hash TEXT PRIMARY KEY, created_at INTEGER NOT NULL);
    CREATE TABLE IF NOT EXISTS orders (id TEXT PRIMARY KEY, session_hash TEXT NOT NULL REFERENCES sessions(token_hash), request_key TEXT NOT NULL, data TEXT NOT NULL, created_at TEXT NOT NULL, UNIQUE(session_hash, request_key));
    CREATE TABLE IF NOT EXISTS audit_log (id INTEGER PRIMARY KEY, actor TEXT NOT NULL, action TEXT NOT NULL, target TEXT NOT NULL, detail TEXT NOT NULL, created_at TEXT NOT NULL);
    CREATE TABLE IF NOT EXISTS admin_users (email TEXT PRIMARY KEY, password_hash TEXT NOT NULL, salt TEXT NOT NULL);
    CREATE TABLE IF NOT EXISTS admin_sessions (token_hash TEXT PRIMARY KEY, email TEXT NOT NULL REFERENCES admin_users(email), expires_at INTEGER NOT NULL);

    CREATE TABLE IF NOT EXISTS categories (
      id TEXT PRIMARY KEY,
      name TEXT NOT NULL,
      subtitle TEXT NOT NULL,
      image TEXT NOT NULL,
      sort_order INTEGER NOT NULL DEFAULT 0,
      active INTEGER NOT NULL DEFAULT 1
    );
    CREATE TABLE IF NOT EXISTS promotions (
      code TEXT PRIMARY KEY,
      title TEXT NOT NULL,
      type TEXT NOT NULL DEFAULT 'percent',
      percent INTEGER NOT NULL DEFAULT 0,
      fixed_amount INTEGER NOT NULL DEFAULT 0,
      minimum INTEGER NOT NULL DEFAULT 0,
      maximum INTEGER NOT NULL DEFAULT 0,
      starts_at TEXT DEFAULT '',
      expires_at TEXT DEFAULT '',
      max_uses INTEGER NOT NULL DEFAULT 0,
      max_per_phone INTEGER NOT NULL DEFAULT 0,
      category_ids TEXT NOT NULL DEFAULT '[]',
      active INTEGER NOT NULL DEFAULT 1,
      created_at TEXT NOT NULL
    );
    CREATE TABLE IF NOT EXISTS store_settings (
      key TEXT PRIMARY KEY,
      value TEXT NOT NULL,
      updated_at TEXT NOT NULL
    );
    CREATE TABLE IF NOT EXISTS branches (
      id TEXT PRIMARY KEY,
      name TEXT NOT NULL,
      address TEXT NOT NULL,
      phone TEXT NOT NULL DEFAULT '',
      areas TEXT NOT NULL DEFAULT '[]',
      is_default INTEGER NOT NULL DEFAULT 0,
      active INTEGER NOT NULL DEFAULT 1
    );
    CREATE TABLE IF NOT EXISTS branch_inventory (
      branch_id TEXT NOT NULL REFERENCES branches(id),
      product_id TEXT NOT NULL REFERENCES products(id),
      stock INTEGER NOT NULL DEFAULT 0 CHECK(stock >= 0),
      PRIMARY KEY (branch_id, product_id)
    );
    CREATE TABLE IF NOT EXISTS stock_movements (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      product_id TEXT NOT NULL,
      branch_id TEXT NOT NULL DEFAULT 'main',
      type TEXT NOT NULL,
      delta INTEGER NOT NULL,
      before_stock INTEGER NOT NULL,
      after_stock INTEGER NOT NULL,
      unit_cost INTEGER NOT NULL DEFAULT 0,
      reference_type TEXT NOT NULL DEFAULT '',
      reference_id TEXT NOT NULL DEFAULT '',
      reason TEXT NOT NULL DEFAULT '',
      actor TEXT NOT NULL,
      created_at TEXT NOT NULL
    );
    CREATE TABLE IF NOT EXISTS inventory_batches (
      id TEXT PRIMARY KEY,
      product_id TEXT NOT NULL,
      branch_id TEXT NOT NULL DEFAULT 'main',
      batch_code TEXT NOT NULL,
      storage_mode TEXT NOT NULL DEFAULT 'chilled',
      received_at TEXT NOT NULL,
      expires_at TEXT NOT NULL,
      initial_qty INTEGER NOT NULL,
      remaining_qty INTEGER NOT NULL CHECK(remaining_qty >= 0),
      cost_price INTEGER NOT NULL DEFAULT 0,
      supplier_id TEXT NOT NULL DEFAULT '',
      note TEXT NOT NULL DEFAULT '',
      created_at TEXT NOT NULL
    );
    CREATE TABLE IF NOT EXISTS stocktakes (
      id TEXT PRIMARY KEY,
      branch_id TEXT NOT NULL DEFAULT 'main',
      title TEXT NOT NULL,
      status TEXT NOT NULL DEFAULT 'draft',
      items TEXT NOT NULL,
      total_variance INTEGER NOT NULL DEFAULT 0,
      variance_value INTEGER NOT NULL DEFAULT 0,
      note TEXT NOT NULL DEFAULT '',
      created_by TEXT NOT NULL,
      approved_by TEXT NOT NULL DEFAULT '',
      created_at TEXT NOT NULL,
      finalized_at TEXT DEFAULT ''
    );
    CREATE TABLE IF NOT EXISTS stock_transfers (
      id TEXT PRIMARY KEY,
      from_branch TEXT NOT NULL,
      to_branch TEXT NOT NULL,
      status TEXT NOT NULL DEFAULT 'pending',
      items TEXT NOT NULL,
      note TEXT NOT NULL DEFAULT '',
      created_by TEXT NOT NULL,
      created_at TEXT NOT NULL,
      completed_at TEXT DEFAULT ''
    );
    CREATE TABLE IF NOT EXISTS suppliers (
      id TEXT PRIMARY KEY,
      name TEXT NOT NULL,
      contact_name TEXT NOT NULL DEFAULT '',
      phone TEXT NOT NULL DEFAULT '',
      email TEXT NOT NULL DEFAULT '',
      address TEXT NOT NULL DEFAULT '',
      payment_terms TEXT NOT NULL DEFAULT 'COD',
      rating REAL NOT NULL DEFAULT 5,
      active INTEGER NOT NULL DEFAULT 1,
      note TEXT NOT NULL DEFAULT '',
      created_at TEXT NOT NULL
    );
    CREATE TABLE IF NOT EXISTS purchase_orders (
      id TEXT PRIMARY KEY,
      supplier_id TEXT NOT NULL,
      branch_id TEXT NOT NULL DEFAULT 'main',
      status TEXT NOT NULL DEFAULT 'draft',
      items TEXT NOT NULL,
      total_cost INTEGER NOT NULL DEFAULT 0,
      paid_amount INTEGER NOT NULL DEFAULT 0,
      note TEXT NOT NULL DEFAULT '',
      created_by TEXT NOT NULL,
      created_at TEXT NOT NULL,
      received_at TEXT DEFAULT ''
    );
    CREATE TABLE IF NOT EXISTS order_returns (
      id TEXT PRIMARY KEY,
      order_id TEXT NOT NULL,
      type TEXT NOT NULL DEFAULT 'refund',
      items TEXT NOT NULL,
      refund_amount INTEGER NOT NULL DEFAULT 0,
      restock INTEGER NOT NULL DEFAULT 0,
      reason TEXT NOT NULL,
      status TEXT NOT NULL DEFAULT 'pending',
      created_by TEXT NOT NULL,
      resolved_by TEXT NOT NULL DEFAULT '',
      created_at TEXT NOT NULL,
      resolved_at TEXT DEFAULT ''
    );
    CREATE TABLE IF NOT EXISTS cod_reconciliations (
      id TEXT PRIMARY KEY,
      shipper_name TEXT NOT NULL DEFAULT '',
      order_ids TEXT NOT NULL,
      expected_amount INTEGER NOT NULL,
      actual_amount INTEGER NOT NULL,
      variance INTEGER NOT NULL DEFAULT 0,
      note TEXT NOT NULL DEFAULT '',
      status TEXT NOT NULL DEFAULT 'closed',
      actor TEXT NOT NULL,
      created_at TEXT NOT NULL
    );
    CREATE TABLE IF NOT EXISTS customer_notes (
      phone TEXT PRIMARY KEY,
      tags TEXT NOT NULL DEFAULT '[]',
      note TEXT NOT NULL DEFAULT '',
      risk_override TEXT NOT NULL DEFAULT '',
      updated_by TEXT NOT NULL,
      updated_at TEXT NOT NULL
    );
    CREATE TABLE IF NOT EXISTS support_tickets (
      id TEXT PRIMARY KEY,
      order_id TEXT NOT NULL DEFAULT '',
      customer_phone TEXT NOT NULL DEFAULT '',
      customer_name TEXT NOT NULL DEFAULT '',
      category TEXT NOT NULL DEFAULT 'quality',
      priority TEXT NOT NULL DEFAULT 'normal',
      status TEXT NOT NULL DEFAULT 'open',
      subject TEXT NOT NULL,
      description TEXT NOT NULL DEFAULT '',
      assignee TEXT NOT NULL DEFAULT '',
      resolution TEXT NOT NULL DEFAULT '',
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    );
    CREATE TABLE IF NOT EXISTS product_reviews (
      id TEXT PRIMARY KEY,
      product_id TEXT NOT NULL,
      customer_name TEXT NOT NULL,
      rating INTEGER NOT NULL,
      comment TEXT NOT NULL,
      status TEXT NOT NULL DEFAULT 'approved',
      reply TEXT NOT NULL DEFAULT '',
      replied_by TEXT NOT NULL DEFAULT '',
      created_at TEXT NOT NULL
    );
    CREATE TABLE IF NOT EXISTS loyalty_ledger (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      phone TEXT NOT NULL,
      points_delta INTEGER NOT NULL,
      reason TEXT NOT NULL,
      reference_id TEXT NOT NULL DEFAULT '',
      actor TEXT NOT NULL,
      created_at TEXT NOT NULL
    );
    CREATE TABLE IF NOT EXISTS approvals (
      id TEXT PRIMARY KEY,
      action_type TEXT NOT NULL,
      title TEXT NOT NULL,
      payload TEXT NOT NULL,
      impact_amount INTEGER NOT NULL DEFAULT 0,
      status TEXT NOT NULL DEFAULT 'pending',
      requested_by TEXT NOT NULL,
      reviewed_by TEXT NOT NULL DEFAULT '',
      review_note TEXT NOT NULL DEFAULT '',
      created_at TEXT NOT NULL,
      reviewed_at TEXT DEFAULT ''
    );
    CREATE TABLE IF NOT EXISTS search_events (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      query TEXT NOT NULL,
      result_count INTEGER NOT NULL DEFAULT 0,
      source TEXT NOT NULL DEFAULT 'storefront',
      created_at TEXT NOT NULL
    );
    CREATE TABLE IF NOT EXISTS zalo_message_logs (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      order_id TEXT NOT NULL DEFAULT '',
      phone TEXT NOT NULL DEFAULT '',
      template_key TEXT NOT NULL,
      content TEXT NOT NULL,
      status TEXT NOT NULL DEFAULT 'queued',
      actor TEXT NOT NULL,
      created_at TEXT NOT NULL
    );
  `);

  ensureColumns(db, 'admin_users', [
    ['name', "TEXT NOT NULL DEFAULT 'Quản trị viên'"],
    ['role', "TEXT NOT NULL DEFAULT 'owner'"],
    ['active', 'INTEGER NOT NULL DEFAULT 1'],
    ['created_at', "TEXT NOT NULL DEFAULT ''"],
  ]);
  ensureColumns(db, 'admin_sessions', [
    ['created_at', 'INTEGER NOT NULL DEFAULT 0'],
    ['user_agent', "TEXT NOT NULL DEFAULT ''"],
  ]);

  const now = new Date().toISOString();
  const insertProduct = db.prepare('INSERT OR IGNORE INTO products (id, data, stock) VALUES (?, ?, ?)');
  for (const p of defaultProducts) insertProduct.run(p.id, JSON.stringify(p), p.stock);

  const insertCat = db.prepare('INSERT OR IGNORE INTO categories (id, name, subtitle, image, sort_order, active) VALUES (?, ?, ?, ?, ?, 1)');
  if(!existingTables.has('categories'))defaultCategories.forEach((c, idx) => insertCat.run(c.id, c.name, c.subtitle, c.image, idx));

  const insertPromo = db.prepare(`INSERT OR IGNORE INTO promotions (code, title, type, percent, fixed_amount, minimum, maximum, starts_at, expires_at, max_uses, max_per_phone, category_ids, active, created_at)
    VALUES (?, ?, 'percent', ?, 0, ?, ?, '', '', 0, 0, '[]', 1, ?)`);
  if(!existingTables.has('promotions'))for (const promo of defaultPromotions) insertPromo.run(promo.code, promo.title, promo.percent, promo.minimum, promo.maximum, now);

  db.prepare(`INSERT OR IGNORE INTO branches (id, name, address, phone, areas, is_default, active) VALUES ('main', 'Kho Trung Tâm KONNI MART', '12 Nguyễn Huệ, Quận 1, TP. Hồ Chí Minh', '1900 6868', '[]', 1, 1)`).run();

  const insertSetting = db.prepare('INSERT OR IGNORE INTO store_settings (key, value, updated_at) VALUES (?, ?, ?)');
  for (const [k, v] of Object.entries(defaultStoreSettings)) insertSetting.run(k, JSON.stringify(v), now);

  return db;
}

export function listProducts(db) {
  return db.prepare('SELECT data, stock FROM products').all().map(row => ({ ...JSON.parse(row.data), stock: row.stock }));
}

export function listCategories(db, includeInactive = false) {
  const sql = includeInactive
    ? 'SELECT id, name, subtitle, image, sort_order AS sortOrder, active FROM categories ORDER BY sort_order ASC, name ASC'
    : 'SELECT id, name, subtitle, image, sort_order AS sortOrder, active FROM categories WHERE active = 1 ORDER BY sort_order ASC, name ASC';
  return db.prepare(sql).all().map(c => ({ ...c, active: Boolean(c.active) }));
}

export function listPromotions(db, includeInactive = false) {
  const sql = includeInactive
    ? 'SELECT * FROM promotions ORDER BY created_at DESC, code ASC'
    : 'SELECT * FROM promotions WHERE active = 1 ORDER BY created_at DESC, code ASC';
  return db.prepare(sql).all().map(p => ({
    code: p.code,
    title: p.title,
    type: p.type,
    percent: p.percent,
    fixedAmount: p.fixed_amount,
    minimum: p.minimum,
    maximum: p.maximum,
    startsAt: p.starts_at || '',
    expiresAt: p.expires_at || '',
    maxUses: p.max_uses,
    maxPerPhone: p.max_per_phone,
    categoryIds: JSON.parse(p.category_ids || '[]'),
    active: Boolean(p.active),
    createdAt: p.created_at,
  }));
}

export function getStoreSetting(db, key, fallback = null) {
  const row = db.prepare('SELECT value FROM store_settings WHERE key = ?').get(key);
  if (!row) return fallback;
  try { return JSON.parse(row.value); } catch { return fallback; }
}

export function setStoreSetting(db, key, value) {
  const now = new Date().toISOString();
  db.prepare('INSERT INTO store_settings (key, value, updated_at) VALUES (?, ?, ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value, updated_at = excluded.updated_at')
    .run(key, JSON.stringify(value), now);
  return value;
}

export function recordStockMovement(db, {
  productId,
  branchId = 'main',
  type,
  delta,
  beforeStock,
  afterStock,
  unitCost = 0,
  referenceType = '',
  referenceId = '',
  reason = '',
  actor,
}) {
  db.prepare(`INSERT INTO stock_movements (product_id, branch_id, type, delta, before_stock, after_stock, unit_cost, reference_type, reference_id, reason, actor, created_at)
    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`)
    .run(productId, branchId, type, delta, beforeStock, afterStock, unitCost, referenceType, referenceId, reason, actor, new Date().toISOString());
}

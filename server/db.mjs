import { DatabaseSync } from 'node:sqlite';
import { randomUUID } from 'node:crypto';
import { mkdirSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import pg from 'pg';
import { categories as defaultCategories, products as defaultProducts, promotions as defaultPromotions } from './catalog.mjs';

const { Pool, types } = pg;
// Parse Postgres int8 (COUNT(*), SUM(...), epoch-ms timestamps) and numeric cleanly into JS Numbers.
types.setTypeParser(20, val => (val === null ? null : Number(val)));
types.setTypeParser(1700, val => (val === null ? null : Number(val)));

export function toPgSql(sql) {
  let out = '';
  let idx = 1;
  let inSingle = false;
  for (let i = 0; i < sql.length; i++) {
    const ch = sql[i];
    if (inSingle) {
      out += ch;
      if (ch === "'" && sql[i + 1] === "'") {
        out += sql[++i];
      } else if (ch === "'") {
        inSingle = false;
      }
      continue;
    }
    if (ch === "'") {
      inSingle = true;
      out += ch;
    } else if (ch === '?') {
      out += `$${idx++}`;
    } else {
      out += ch;
    }
  }
  return out;
}

const SQLITE_SCHEMA = `PRAGMA foreign_keys = ON; PRAGMA journal_mode = WAL; PRAGMA busy_timeout = 5000;
  CREATE TABLE IF NOT EXISTS products (id TEXT PRIMARY KEY, data TEXT NOT NULL, stock INTEGER NOT NULL CHECK(stock >= 0));
  CREATE TABLE IF NOT EXISTS sessions (token_hash TEXT PRIMARY KEY, created_at INTEGER NOT NULL);
  CREATE TABLE IF NOT EXISTS orders (id TEXT PRIMARY KEY, session_hash TEXT NOT NULL REFERENCES sessions(token_hash), request_key TEXT NOT NULL, data TEXT NOT NULL, created_at TEXT NOT NULL, UNIQUE(session_hash, request_key));
  CREATE TABLE IF NOT EXISTS audit_log (id INTEGER PRIMARY KEY, actor TEXT NOT NULL, action TEXT NOT NULL, target TEXT NOT NULL, detail TEXT NOT NULL, created_at TEXT NOT NULL);
  CREATE TABLE IF NOT EXISTS admin_users (email TEXT PRIMARY KEY, password_hash TEXT NOT NULL, salt TEXT NOT NULL);
  CREATE TABLE IF NOT EXISTS admin_sessions (token_hash TEXT PRIMARY KEY, email TEXT NOT NULL REFERENCES admin_users(email), expires_at INTEGER NOT NULL);
  CREATE TABLE IF NOT EXISTS admin_revoked_tokens (token_hash TEXT PRIMARY KEY, expires_at INTEGER NOT NULL);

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
  );`;

const PG_SCHEMA = `
  CREATE TABLE IF NOT EXISTS public.products (id TEXT PRIMARY KEY, data TEXT NOT NULL, stock INTEGER NOT NULL CHECK (stock >= 0));
  CREATE TABLE IF NOT EXISTS public.sessions (token_hash TEXT PRIMARY KEY, created_at BIGINT NOT NULL);
  CREATE TABLE IF NOT EXISTS public.orders (id TEXT PRIMARY KEY, session_hash TEXT NOT NULL REFERENCES public.sessions(token_hash), request_key TEXT NOT NULL, data TEXT NOT NULL, created_at TEXT NOT NULL, UNIQUE (session_hash, request_key));
  CREATE TABLE IF NOT EXISTS public.audit_log (id BIGINT GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY, actor TEXT NOT NULL, action TEXT NOT NULL, target TEXT NOT NULL, detail TEXT NOT NULL, created_at TEXT NOT NULL);
  CREATE TABLE IF NOT EXISTS public.admin_users (email TEXT PRIMARY KEY, password_hash TEXT NOT NULL, salt TEXT NOT NULL, name TEXT NOT NULL DEFAULT 'Quản trị viên', role TEXT NOT NULL DEFAULT 'owner', active INTEGER NOT NULL DEFAULT 1, created_at TEXT NOT NULL DEFAULT '', sessions_valid_after BIGINT NOT NULL DEFAULT 0);
  CREATE TABLE IF NOT EXISTS public.admin_sessions (token_hash TEXT PRIMARY KEY, email TEXT NOT NULL REFERENCES public.admin_users(email), expires_at BIGINT NOT NULL, created_at BIGINT NOT NULL DEFAULT 0, user_agent TEXT NOT NULL DEFAULT '');
  CREATE TABLE IF NOT EXISTS public.admin_revoked_tokens (token_hash TEXT PRIMARY KEY, expires_at BIGINT NOT NULL);
  CREATE TABLE IF NOT EXISTS public.categories (id TEXT PRIMARY KEY, name TEXT NOT NULL, subtitle TEXT NOT NULL, image TEXT NOT NULL, sort_order INTEGER NOT NULL DEFAULT 0, active INTEGER NOT NULL DEFAULT 1);
  CREATE TABLE IF NOT EXISTS public.promotions (code TEXT PRIMARY KEY, title TEXT NOT NULL, type TEXT NOT NULL DEFAULT 'percent', percent INTEGER NOT NULL DEFAULT 0, fixed_amount INTEGER NOT NULL DEFAULT 0, minimum INTEGER NOT NULL DEFAULT 0, maximum INTEGER NOT NULL DEFAULT 0, starts_at TEXT DEFAULT '', expires_at TEXT DEFAULT '', max_uses INTEGER NOT NULL DEFAULT 0, max_per_phone INTEGER NOT NULL DEFAULT 0, category_ids TEXT NOT NULL DEFAULT '[]', active INTEGER NOT NULL DEFAULT 1, created_at TEXT NOT NULL);
  CREATE TABLE IF NOT EXISTS public.store_settings (key TEXT PRIMARY KEY, value TEXT NOT NULL, updated_at TEXT NOT NULL);
  CREATE TABLE IF NOT EXISTS public.branches (id TEXT PRIMARY KEY, name TEXT NOT NULL, address TEXT NOT NULL, phone TEXT NOT NULL DEFAULT '', areas TEXT NOT NULL DEFAULT '[]', is_default INTEGER NOT NULL DEFAULT 0, active INTEGER NOT NULL DEFAULT 1);
  CREATE TABLE IF NOT EXISTS public.branch_inventory (branch_id TEXT NOT NULL REFERENCES public.branches(id), product_id TEXT NOT NULL REFERENCES public.products(id), stock INTEGER NOT NULL DEFAULT 0 CHECK (stock >= 0), PRIMARY KEY (branch_id, product_id));
  CREATE TABLE IF NOT EXISTS public.stock_movements (id BIGINT GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY, product_id TEXT NOT NULL, branch_id TEXT NOT NULL DEFAULT 'main', type TEXT NOT NULL, delta INTEGER NOT NULL, before_stock INTEGER NOT NULL, after_stock INTEGER NOT NULL, unit_cost INTEGER NOT NULL DEFAULT 0, reference_type TEXT NOT NULL DEFAULT '', reference_id TEXT NOT NULL DEFAULT '', reason TEXT NOT NULL DEFAULT '', actor TEXT NOT NULL, created_at TEXT NOT NULL);
  CREATE TABLE IF NOT EXISTS public.inventory_batches (id TEXT PRIMARY KEY, product_id TEXT NOT NULL, branch_id TEXT NOT NULL DEFAULT 'main', batch_code TEXT NOT NULL, storage_mode TEXT NOT NULL DEFAULT 'chilled', received_at TEXT NOT NULL, expires_at TEXT NOT NULL, initial_qty INTEGER NOT NULL, remaining_qty INTEGER NOT NULL CHECK (remaining_qty >= 0), cost_price INTEGER NOT NULL DEFAULT 0, supplier_id TEXT NOT NULL DEFAULT '', note TEXT NOT NULL DEFAULT '', created_at TEXT NOT NULL);
  CREATE TABLE IF NOT EXISTS public.stocktakes (id TEXT PRIMARY KEY, branch_id TEXT NOT NULL DEFAULT 'main', title TEXT NOT NULL, status TEXT NOT NULL DEFAULT 'draft', items TEXT NOT NULL, total_variance INTEGER NOT NULL DEFAULT 0, variance_value INTEGER NOT NULL DEFAULT 0, note TEXT NOT NULL DEFAULT '', created_by TEXT NOT NULL, approved_by TEXT NOT NULL DEFAULT '', created_at TEXT NOT NULL, finalized_at TEXT DEFAULT '');
  CREATE TABLE IF NOT EXISTS public.stock_transfers (id TEXT PRIMARY KEY, from_branch TEXT NOT NULL, to_branch TEXT NOT NULL, status TEXT NOT NULL DEFAULT 'pending', items TEXT NOT NULL, note TEXT NOT NULL DEFAULT '', created_by TEXT NOT NULL, created_at TEXT NOT NULL, completed_at TEXT DEFAULT '');
  CREATE TABLE IF NOT EXISTS public.suppliers (id TEXT PRIMARY KEY, name TEXT NOT NULL, contact_name TEXT NOT NULL DEFAULT '', phone TEXT NOT NULL DEFAULT '', email TEXT NOT NULL DEFAULT '', address TEXT NOT NULL DEFAULT '', payment_terms TEXT NOT NULL DEFAULT 'COD', rating DOUBLE PRECISION NOT NULL DEFAULT 5, active INTEGER NOT NULL DEFAULT 1, note TEXT NOT NULL DEFAULT '', created_at TEXT NOT NULL);
  CREATE TABLE IF NOT EXISTS public.purchase_orders (id TEXT PRIMARY KEY, supplier_id TEXT NOT NULL, branch_id TEXT NOT NULL DEFAULT 'main', status TEXT NOT NULL DEFAULT 'draft', items TEXT NOT NULL, total_cost INTEGER NOT NULL DEFAULT 0, paid_amount INTEGER NOT NULL DEFAULT 0, note TEXT NOT NULL DEFAULT '', created_by TEXT NOT NULL, created_at TEXT NOT NULL, received_at TEXT DEFAULT '');
  CREATE TABLE IF NOT EXISTS public.order_returns (id TEXT PRIMARY KEY, order_id TEXT NOT NULL, type TEXT NOT NULL DEFAULT 'refund', items TEXT NOT NULL, refund_amount INTEGER NOT NULL DEFAULT 0, restock INTEGER NOT NULL DEFAULT 0, reason TEXT NOT NULL, status TEXT NOT NULL DEFAULT 'pending', created_by TEXT NOT NULL, resolved_by TEXT NOT NULL DEFAULT '', created_at TEXT NOT NULL, resolved_at TEXT DEFAULT '');
  CREATE TABLE IF NOT EXISTS public.cod_reconciliations (id TEXT PRIMARY KEY, shipper_name TEXT NOT NULL DEFAULT '', order_ids TEXT NOT NULL, expected_amount INTEGER NOT NULL, actual_amount INTEGER NOT NULL, variance INTEGER NOT NULL DEFAULT 0, note TEXT NOT NULL DEFAULT '', status TEXT NOT NULL DEFAULT 'closed', actor TEXT NOT NULL, created_at TEXT NOT NULL);
  CREATE TABLE IF NOT EXISTS public.customer_notes (phone TEXT PRIMARY KEY, tags TEXT NOT NULL DEFAULT '[]', note TEXT NOT NULL DEFAULT '', risk_override TEXT NOT NULL DEFAULT '', updated_by TEXT NOT NULL, updated_at TEXT NOT NULL);
  CREATE TABLE IF NOT EXISTS public.support_tickets (id TEXT PRIMARY KEY, order_id TEXT NOT NULL DEFAULT '', customer_phone TEXT NOT NULL DEFAULT '', customer_name TEXT NOT NULL DEFAULT '', category TEXT NOT NULL DEFAULT 'quality', priority TEXT NOT NULL DEFAULT 'normal', status TEXT NOT NULL DEFAULT 'open', subject TEXT NOT NULL, description TEXT NOT NULL DEFAULT '', assignee TEXT NOT NULL DEFAULT '', resolution TEXT NOT NULL DEFAULT '', created_at TEXT NOT NULL, updated_at TEXT NOT NULL);
  CREATE TABLE IF NOT EXISTS public.product_reviews (id TEXT PRIMARY KEY, product_id TEXT NOT NULL, customer_name TEXT NOT NULL, rating INTEGER NOT NULL, comment TEXT NOT NULL, status TEXT NOT NULL DEFAULT 'approved', reply TEXT NOT NULL DEFAULT '', replied_by TEXT NOT NULL DEFAULT '', created_at TEXT NOT NULL);
  CREATE TABLE IF NOT EXISTS public.loyalty_ledger (id BIGINT GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY, phone TEXT NOT NULL, points_delta INTEGER NOT NULL, reason TEXT NOT NULL, reference_id TEXT NOT NULL DEFAULT '', actor TEXT NOT NULL, created_at TEXT NOT NULL);
  CREATE TABLE IF NOT EXISTS public.approvals (id TEXT PRIMARY KEY, action_type TEXT NOT NULL, title TEXT NOT NULL, payload TEXT NOT NULL, impact_amount INTEGER NOT NULL DEFAULT 0, status TEXT NOT NULL DEFAULT 'pending', requested_by TEXT NOT NULL, reviewed_by TEXT NOT NULL DEFAULT '', review_note TEXT NOT NULL DEFAULT '', created_at TEXT NOT NULL, reviewed_at TEXT DEFAULT '');
  CREATE TABLE IF NOT EXISTS public.search_events (id BIGINT GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY, query TEXT NOT NULL, result_count INTEGER NOT NULL DEFAULT 0, source TEXT NOT NULL DEFAULT 'storefront', created_at TEXT NOT NULL);
  CREATE TABLE IF NOT EXISTS public.zalo_message_logs (id BIGINT GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY, order_id TEXT NOT NULL DEFAULT '', phone TEXT NOT NULL DEFAULT '', template_key TEXT NOT NULL, content TEXT NOT NULL, status TEXT NOT NULL DEFAULT 'queued', actor TEXT NOT NULL, created_at TEXT NOT NULL);
`;

const DELIVERY_SCHEMA = `
  CREATE TABLE IF NOT EXISTS delivery_settings (id INTEGER PRIMARY KEY CHECK (id = 1), revision TEXT NOT NULL, data TEXT NOT NULL);
  CREATE TABLE IF NOT EXISTS delivery_verifications (id TEXT PRIMARY KEY, session_hash TEXT NOT NULL REFERENCES sessions(token_hash), area_id TEXT NOT NULL, address_id TEXT NOT NULL, input_hash TEXT NOT NULL, address TEXT NOT NULL, expires_at BIGINT NOT NULL);
  CREATE INDEX IF NOT EXISTS delivery_verification_expiry ON delivery_verifications(expires_at);
  CREATE TABLE IF NOT EXISTS delivery_quotes (session_hash TEXT NOT NULL REFERENCES sessions(token_hash), fingerprint TEXT NOT NULL, expires_at BIGINT NOT NULL, PRIMARY KEY (session_hash, fingerprint));
  CREATE INDEX IF NOT EXISTS delivery_quote_expiry ON delivery_quotes(expires_at);
  CREATE TABLE IF NOT EXISTS delivery_reservations (order_id TEXT PRIMARY KEY REFERENCES orders(id), area_id TEXT NOT NULL, slot_id TEXT NOT NULL, released INTEGER NOT NULL DEFAULT 0 CHECK (released IN (0, 1)));
  CREATE INDEX IF NOT EXISTS delivery_reservation_slot ON delivery_reservations(area_id, slot_id, released);
`;

function ensureSqliteColumns(raw, table, columns) {
  const existing = new Set(raw.prepare(`PRAGMA table_info(${table})`).all().map(c => c.name));
  for (const [name, ddl] of columns) {
    if (!existing.has(name)) raw.exec(`ALTER TABLE ${table} ADD COLUMN ${name} ${ddl}`);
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

function createSqliteAdapter(raw) {
  let txQueue = Promise.resolve();
  const baseOps = {
    dialect: 'sqlite',
    async get(sql, ...params) {
      return raw.prepare(sql).get(...params);
    },
    async all(sql, ...params) {
      return raw.prepare(sql).all(...params);
    },
    async run(sql, ...params) {
      const res = raw.prepare(sql).run(...params);
      return { changes: Number(res.changes ?? 0) };
    },
    async exec(sql) {
      raw.exec(sql);
    },
  };
  return {
    ...baseOps,
    transaction(fn) {
      const next = txQueue.then(async () => {
        raw.exec('BEGIN IMMEDIATE');
        try {
          const out = await fn(baseOps);
          raw.exec('COMMIT');
          return out;
        } catch (err) {
          raw.exec('ROLLBACK');
          throw err;
        }
      });
      txQueue = next.catch(() => {});
      return next;
    },
    async healthLabel() {
      return raw.prepare('PRAGMA journal_mode').get()?.journal_mode || 'sqlite';
    },
    async close() {
      raw.close();
    },
  };
}

function createPgAdapter(pool) {
  const wrapRunner = (runner) => ({
    dialect: 'postgres',
    async get(sql, ...params) {
      const r = await runner.query(toPgSql(sql), params);
      return r.rows[0];
    },
    async all(sql, ...params) {
      const r = await runner.query(toPgSql(sql), params);
      return r.rows;
    },
    async run(sql, ...params) {
      const r = await runner.query(toPgSql(sql), params);
      return { changes: r.rowCount ?? 0 };
    },
    async exec(sql) {
      await runner.query(sql);
    },
  });
  const baseOps = wrapRunner(pool);
  return {
    ...baseOps,
    async transaction(fn) {
      const client = await pool.connect();
      const tx = wrapRunner(client);
      try {
        await client.query('BEGIN');
        const out = await fn(tx);
        await client.query('COMMIT');
        return out;
      } catch (err) {
        await client.query('ROLLBACK').catch(() => {});
        throw err;
      } finally {
        client.release();
      }
    },
    async healthLabel() {
      await pool.query('SELECT 1');
      return 'supabase-postgres';
    },
    async close() {
      await pool.end();
    },
  };
}

async function seedDatabaseIfEmpty(db) {
  const row = await db.get('SELECT COUNT(*) AS count FROM store_settings');
  if (Number(row?.count || 0) > 0) return;

  const now = new Date().toISOString();
  await db.transaction(async (tx) => {
    const again = await tx.get('SELECT COUNT(*) AS count FROM store_settings');
    if (Number(again?.count || 0) > 0) return;

    for (const p of defaultProducts) {
      await tx.run('INSERT INTO products (id, data, stock) VALUES (?, ?, ?) ON CONFLICT DO NOTHING', p.id, JSON.stringify(p), p.stock);
    }
    for (let idx = 0; idx < defaultCategories.length; idx++) {
      const c = defaultCategories[idx];
      await tx.run(
        'INSERT INTO categories (id, name, subtitle, image, sort_order, active) VALUES (?, ?, ?, ?, ?, 1) ON CONFLICT DO NOTHING',
        c.id, c.name, c.subtitle, c.image, idx,
      );
    }
    for (const promo of defaultPromotions) {
      await tx.run(
        `INSERT INTO promotions (code, title, type, percent, fixed_amount, minimum, maximum, starts_at, expires_at, max_uses, max_per_phone, category_ids, active, created_at)
         VALUES (?, ?, 'percent', ?, 0, ?, ?, '', '', 0, 0, '[]', 1, ?) ON CONFLICT DO NOTHING`,
        promo.code, promo.title, promo.percent, promo.minimum, promo.maximum, now,
      );
    }
    await tx.run(
      `INSERT INTO branches (id, name, address, phone, areas, is_default, active)
       VALUES ('main', 'Kho Trung Tâm KONNI MART', '12 Nguyễn Huệ, Quận 1, TP. Hồ Chí Minh', '1900 6868', '[]', 1, 1) ON CONFLICT DO NOTHING`,
    );
    for (const [k, v] of Object.entries(defaultStoreSettings)) {
      await tx.run(
        'INSERT INTO store_settings (key, value, updated_at) VALUES (?, ?, ?) ON CONFLICT DO NOTHING',
        k, JSON.stringify(v), now,
      );
    }
  });
}

export function resolveDatabaseTarget(env = process.env, fallback = './data/store.sqlite') {
  return (
    env.DATABASE_URL ||
    env.POSTGRES_URL ||
    env.POSTGRES_PRISMA_URL ||
    env.SUPABASE_DB_URL ||
    env.POSTGRES_URL_NON_POOLING ||
    env.DATABASE_PATH ||
    fallback
  );
}

export function buildPgPoolConfig(rawUrl) {
  const trimmed = String(rawUrl || '').trim();
  const parsed = new URL(trimmed);
  const sslDisabled = parsed.searchParams.get('sslmode') === 'disable' || /localhost|127\.0\.0\.1/i.test(parsed.hostname);
  parsed.searchParams.delete('sslmode');
  return {
    connectionString: parsed.toString(),
    max: 5,
    idleTimeoutMillis: 20000,
    connectionTimeoutMillis: 10000,
    ...(!sslDisabled ? { ssl: { rejectUnauthorized: false } } : {}),
  };
}

async function ensureDeliveryTables(db) {
  await db.transaction(async (tx) => {
    if (tx.dialect === 'postgres') await tx.get('SELECT pg_advisory_xact_lock(63120952)');
    await tx.exec(DELIVERY_SCHEMA);
    await tx.run(
      'INSERT INTO delivery_settings (id, revision, data) VALUES (1, ?, ?) ON CONFLICT DO NOTHING',
      randomUUID(),
      JSON.stringify({ enabled: false, areas: [] }),
    );
  });
}

export async function openDatabase(target = resolveDatabaseTarget()) {
  const str = String(target || './data/store.sqlite').trim();
  if (/^postgres(ql)?:\/\//i.test(str)) {
    const pool = new Pool(buildPgPoolConfig(str));
    const db = createPgAdapter(pool);
    const reg = await db.get("SELECT to_regclass('public.store_settings') AS tbl");
    if (!reg?.tbl) {
      await db.exec(PG_SCHEMA);
    }
    await ensureDeliveryTables(db);
    await seedDatabaseIfEmpty(db);
    return db;
  }

  if (str !== ':memory:') mkdirSync(dirname(resolve(str)), { recursive: true });
  const raw = new DatabaseSync(str);
  raw.exec(SQLITE_SCHEMA);
  ensureSqliteColumns(raw, 'admin_users', [
    ['name', "TEXT NOT NULL DEFAULT 'Quản trị viên'"],
    ['role', "TEXT NOT NULL DEFAULT 'owner'"],
    ['active', 'INTEGER NOT NULL DEFAULT 1'],
    ['created_at', "TEXT NOT NULL DEFAULT ''"],
    ['sessions_valid_after', 'INTEGER NOT NULL DEFAULT 0'],
  ]);
  ensureSqliteColumns(raw, 'admin_sessions', [
    ['created_at', 'INTEGER NOT NULL DEFAULT 0'],
    ['user_agent', "TEXT NOT NULL DEFAULT ''"],
  ]);
  const db = createSqliteAdapter(raw);
  await ensureDeliveryTables(db);
  await seedDatabaseIfEmpty(db);
  return db;
}

export async function listProducts(db) {
  const rows = await db.all('SELECT data, stock FROM products');
  return rows.map(row => ({ ...JSON.parse(row.data), stock: row.stock }));
}

export async function listCategories(db, includeInactive = false) {
  const sql = includeInactive
    ? 'SELECT id, name, subtitle, image, sort_order AS "sortOrder", active FROM categories ORDER BY sort_order ASC, name ASC'
    : 'SELECT id, name, subtitle, image, sort_order AS "sortOrder", active FROM categories WHERE active = 1 ORDER BY sort_order ASC, name ASC';
  const rows = await db.all(sql);
  return rows.map(c => ({ ...c, active: Boolean(c.active) }));
}

export async function listPromotions(db, includeInactive = false) {
  const sql = includeInactive
    ? 'SELECT * FROM promotions ORDER BY created_at DESC, code ASC'
    : 'SELECT * FROM promotions WHERE active = 1 ORDER BY created_at DESC, code ASC';
  const rows = await db.all(sql);
  return rows.map(p => ({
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

export async function getStoreSettingMeta(db, key, fallback = null) {
  const row = await db.get('SELECT value, updated_at FROM store_settings WHERE key = ?', key);
  if (!row) return { value: fallback, updatedAt: '' };
  try { return { value: JSON.parse(row.value), updatedAt: row.updated_at || '' }; } catch { return { value: fallback, updatedAt: row.updated_at || '' }; }
}

export async function getStoreSetting(db, key, fallback = null) {
  const meta = await getStoreSettingMeta(db, key, fallback);
  return meta.value;
}

export async function setStoreSetting(db, key, value) {
  const now = new Date().toISOString();
  await db.run(
    'INSERT INTO store_settings (key, value, updated_at) VALUES (?, ?, ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value, updated_at = excluded.updated_at',
    key, JSON.stringify(value), now,
  );
  return value;
}

export async function recordStockMovement(db, {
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
  await db.run(
    `INSERT INTO stock_movements (product_id, branch_id, type, delta, before_stock, after_stock, unit_cost, reference_type, reference_id, reason, actor, created_at)
     VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
    productId, branchId, type, delta, beforeStock, afterStock, unitCost, referenceType, referenceId, reason, actor, new Date().toISOString(),
  );
}

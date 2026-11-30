import { randomBytes, scrypt, timingSafeEqual, createHash } from 'node:crypto';
import { promisify } from 'node:util';

const derive = promisify(scrypt);
const tokenHash = token => createHash('sha256').update(token).digest('hex');
const normalize = email => email.trim().toLowerCase();

export const ADMIN_ROLES = ['owner', 'manager', 'staff_orders', 'staff_warehouse'];

const ROLE_PERMISSIONS = {
  owner: ['*'],
  manager: [
    'overview.read', 'orders.read', 'orders.write', 'orders.fulfill', 'returns.read', 'returns.write',
    'products.read', 'products.write', 'categories.write', 'inventory.read', 'inventory.write',
    'batches.read', 'batches.write', 'stocktakes.read', 'stocktakes.write', 'branches.read', 'branches.write',
    'purchasing.read', 'purchasing.write', 'customers.read', 'customers.write',
    'tickets.read', 'tickets.write', 'reviews.write', 'loyalty.write',
    'promotions.read', 'promotions.write', 'cms.write', 'cod.read', 'cod.write',
    'reports.read', 'audit.read', 'approvals.read', 'approvals.request', 'approvals.review',
    'users.read', 'sessions.read', 'incidents.read', 'zalo.write',
  ],
  staff_orders: [
    'overview.read', 'orders.read', 'orders.write', 'orders.fulfill', 'returns.read', 'returns.write',
    'products.read', 'customers.read', 'customers.write', 'tickets.read', 'tickets.write',
    'reviews.write', 'promotions.read', 'approvals.read', 'approvals.request', 'zalo.write',
  ],
  staff_warehouse: [
    'overview.read', 'orders.read', 'orders.fulfill',
    'products.read', 'inventory.read', 'inventory.write',
    'batches.read', 'batches.write', 'stocktakes.read', 'stocktakes.write', 'branches.read',
    'purchasing.read', 'purchasing.write', 'approvals.read', 'approvals.request',
  ],
};

export function hasPermission(role, permission) {
  const perms = ROLE_PERMISSIONS[role] || [];
  return perms.includes('*') || perms.includes(permission);
}

export async function setAdmin(db, email, password, options = {}) {
  const salt = randomBytes(16).toString('hex');
  const digest = (await derive(password, salt, 64)).toString('hex');
  const role = ADMIN_ROLES.includes(options.role) ? options.role : 'owner';
  const name = (options.name || 'Quản trị viên').trim();
  const active = options.active === false ? 0 : 1;
  const now = new Date().toISOString();
  db.exec('BEGIN IMMEDIATE');
  try {
    db.prepare(`INSERT INTO admin_users (email, password_hash, salt, name, role, active, created_at)
      VALUES (?, ?, ?, ?, ?, ?, ?)
      ON CONFLICT(email) DO UPDATE SET
        password_hash = excluded.password_hash,
        salt = excluded.salt,
        name = COALESCE(NULLIF(?, ''), admin_users.name),
        role = COALESCE(?, admin_users.role),
        active = ?`)
      .run(normalize(email), digest, salt, name, role, active, now, options.name ? name : '', options.role ? role : null, active);
    db.prepare('DELETE FROM admin_sessions WHERE email = ?').run(normalize(email));
    db.exec('COMMIT');
  } catch (e) { db.exec('ROLLBACK'); throw e; }
}

export async function loginAdmin(db, email, password, userAgent = '') {
  const user = db.prepare('SELECT * FROM admin_users WHERE email = ?').get(normalize(email));
  // Do the same work for unknown emails to avoid a cheap account-existence probe.
  const supplied = await derive(password, user?.salt || '00000000000000000000000000000000', 64);
  const expected = Buffer.from(user?.password_hash || '00'.repeat(64), 'hex');
  if (!timingSafeEqual(supplied, expected) || !user || user.active === 0) return null;
  const token = randomBytes(32).toString('hex');
  const now = Date.now();
  const expiresAt = now + 8 * 60 * 60 * 1000;
  db.prepare('DELETE FROM admin_sessions WHERE expires_at <= ?').run(now);
  db.prepare('INSERT INTO admin_sessions (token_hash, email, expires_at, created_at, user_agent) VALUES (?, ?, ?, ?, ?)')
    .run(tokenHash(token), user.email, expiresAt, now, String(userAgent).slice(0, 180));
  return {
    token,
    email: user.email,
    name: user.name || 'Quản trị viên',
    role: user.role || 'owner',
    expiresAt,
  };
}

export function findAdminSession(db, token) {
  if (!/^[a-f0-9]{64}$/.test(token)) return null;
  const row = db.prepare(`SELECT s.email, u.name, u.role, u.active
    FROM admin_sessions s
    JOIN admin_users u ON u.email = s.email
    WHERE s.token_hash = ? AND s.expires_at > ?`).get(tokenHash(token), Date.now());
  if (!row || row.active === 0) return null;
  return { email: row.email, name: row.name || 'Quản trị viên', role: row.role || 'owner' };
}

export function revokeAdminSession(db, token) {
  db.prepare('DELETE FROM admin_sessions WHERE token_hash = ?').run(tokenHash(token));
}

export function revokeAdminSessionByPrefix(db, prefix) {
  return db.prepare('DELETE FROM admin_sessions WHERE token_hash LIKE ?').run(`${prefix}%`).changes;
}

export function listAdminUsers(db) {
  return db.prepare('SELECT email, name, role, active, created_at AS createdAt FROM admin_users ORDER BY created_at ASC, email ASC')
    .all()
    .map(u => ({ ...u, active: Boolean(u.active) }));
}

export function listAdminSessions(db) {
  return db.prepare(`SELECT substr(s.token_hash, 1, 12) AS sessionId, s.email, u.name, u.role, s.created_at AS createdAt, s.expires_at AS expiresAt, s.user_agent AS userAgent
    FROM admin_sessions s
    JOIN admin_users u ON u.email = s.email
    WHERE s.expires_at > ?
    ORDER BY s.created_at DESC`)
    .all(Date.now());
}

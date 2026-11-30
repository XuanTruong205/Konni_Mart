import { randomBytes, scrypt, timingSafeEqual, createHash, createHmac } from 'node:crypto';
import { promisify } from 'node:util';

const derive = promisify(scrypt);
const tokenHash = token => createHash('sha256').update(token).digest('hex');
const normalize = email => email.trim().toLowerCase();
const SESSION_TTL_MS = 8 * 60 * 60 * 1000;
const ADMIN_PROOF_COOKIE = 'km_admin_proof';

export function getAdminSessionSecret() {
  const secret = String(process.env.ADMIN_SESSION_SECRET || '').trim();
  return secret.length >= 16 ? secret : '';
}

function parseCookieValue(cookieHeader, name) {
  if (!cookieHeader) return '';
  for (const part of String(cookieHeader).split(';')) {
    const idx = part.indexOf('=');
    if (idx <= 0) continue;
    if (part.slice(0, idx).trim() === name) return part.slice(idx + 1).trim();
  }
  return '';
}

function isSecureRequest(req) {
  return Boolean(req?.secure || req?.get?.('x-forwarded-proto') === 'https');
}

export function createAdminProofToken({ email, token, expiresAt, issuedAt }, secret = getAdminSessionSecret()) {
  if (!secret || !email || !token || !expiresAt) return '';
  const payload = {
    e: normalize(email),
    th: tokenHash(token),
    exp: Number(expiresAt),
    iat: Number(issuedAt ?? (Number(expiresAt) - SESSION_TTL_MS)),
  };
  const b64 = Buffer.from(JSON.stringify(payload)).toString('base64url');
  const sig = createHmac('sha256', secret).update(b64).digest('base64url');
  return `${b64}.${sig}`;
}

export function verifyAdminProofToken(cookieHeader, token, secret = getAdminSessionSecret()) {
  if (!secret || !cookieHeader || !/^[a-f0-9]{64}$/.test(token)) return null;
  const raw = parseCookieValue(cookieHeader, ADMIN_PROOF_COOKIE);
  const dot = raw.indexOf('.');
  if (dot <= 0) return null;
  const b64 = raw.slice(0, dot);
  const sig = raw.slice(dot + 1);
  if (!b64 || !sig) return null;
  try {
    const expectedSig = createHmac('sha256', secret).update(b64).digest();
    const suppliedSig = Buffer.from(sig, 'base64url');
    if (expectedSig.length !== suppliedSig.length || !timingSafeEqual(expectedSig, suppliedSig)) return null;
    const payload = JSON.parse(Buffer.from(b64, 'base64url').toString('utf8'));
    if (!payload || typeof payload.e !== 'string' || typeof payload.th !== 'string') return null;
    if (payload.th !== tokenHash(token) || Number(payload.exp) <= Date.now()) return null;
    return { email: normalize(payload.e), expiresAt: Number(payload.exp), issuedAt: Number(payload.iat || 0) };
  } catch {
    return null;
  }
}

export function buildAdminProofCookie(req, sessionResult, secret = getAdminSessionSecret()) {
  const val = createAdminProofToken(sessionResult, secret);
  if (!val) return '';
  const maxAge = Math.max(0, Math.floor((Number(sessionResult.expiresAt) - Date.now()) / 1000));
  return `${ADMIN_PROOF_COOKIE}=${val}; Path=/api/admin; HttpOnly; SameSite=Lax; Max-Age=${maxAge}${isSecureRequest(req) ? '; Secure' : ''}`;
}

export function buildClearAdminProofCookie(req) {
  return `${ADMIN_PROOF_COOKIE}=; Path=/api/admin; HttpOnly; SameSite=Lax; Max-Age=0${isSecureRequest(req) ? '; Secure' : ''}`;
}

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
  const emailKey = normalize(email);

  await db.transaction(async (tx) => {
    const existed = await tx.get('SELECT email FROM admin_users WHERE email = ?', emailKey);
    const validAfter = existed ? Date.now() : 0;
    await tx.run(
      `INSERT INTO admin_users (email, password_hash, salt, name, role, active, created_at, sessions_valid_after)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?)
       ON CONFLICT(email) DO UPDATE SET
         password_hash = excluded.password_hash,
         salt = excluded.salt,
         name = COALESCE(NULLIF(?, ''), admin_users.name),
         role = COALESCE(?, admin_users.role),
         active = ?,
         sessions_valid_after = ?`,
      emailKey, digest, salt, name, role, active, now, validAfter,
      options.name ? name : '', options.role ? role : null, active, validAfter,
    );
    if (existed) {
      const stale = await tx.all('SELECT token_hash, expires_at FROM admin_sessions WHERE email = ?', emailKey);
      for (const s of stale) {
        await tx.run(
          'INSERT INTO admin_revoked_tokens (token_hash, expires_at) VALUES (?, ?) ON CONFLICT (token_hash) DO UPDATE SET expires_at = excluded.expires_at',
          s.token_hash, s.expires_at,
        );
      }
    }
    await tx.run('DELETE FROM admin_sessions WHERE email = ?', emailKey);
  });
}

export async function loginAdmin(db, email, password, userAgent = '') {
  const user = await db.get('SELECT * FROM admin_users WHERE email = ?', normalize(email));
  // Do the same work for unknown emails to avoid a cheap account-existence probe.
  const supplied = await derive(password, user?.salt || '00000000000000000000000000000000', 64);
  const expected = Buffer.from(user?.password_hash || '00'.repeat(64), 'hex');
  if (!timingSafeEqual(supplied, expected) || !user || user.active === 0) return null;
  const token = randomBytes(32).toString('hex');
  const now = Math.max(Date.now(), Number(user.sessions_valid_after || 0));
  const expiresAt = now + SESSION_TTL_MS;
  await db.run('DELETE FROM admin_sessions WHERE expires_at <= ?', now);
  await db.run(
    'INSERT INTO admin_sessions (token_hash, email, expires_at, created_at, user_agent) VALUES (?, ?, ?, ?, ?)',
    tokenHash(token), user.email, expiresAt, now, String(userAgent).slice(0, 180),
  );
  return {
    token,
    email: user.email,
    name: user.name || 'Quản trị viên',
    role: user.role || 'owner',
    expiresAt,
  };
}

export async function findAdminSession(db, token, cookieHeader = '', secret = getAdminSessionSecret()) {
  if (!/^[a-f0-9]{64}$/.test(token)) return null;
  const th = tokenHash(token);
  const now = Date.now();
  const row = await db.get(
    `SELECT s.email, u.name, u.role, u.active
     FROM admin_sessions s
     JOIN admin_users u ON u.email = s.email
     WHERE s.token_hash = ? AND s.expires_at > ?`,
    th, now,
  );
  if (row) {
    if (row.active === 0) return null;
    return { email: row.email, name: row.name || 'Quản trị viên', role: row.role || 'owner' };
  }
  if (!secret || !cookieHeader) return null;
  const proof = verifyAdminProofToken(cookieHeader, token, secret);
  if (!proof) return null;
  await db.run('DELETE FROM admin_revoked_tokens WHERE expires_at <= ?', now);
  if (await db.get('SELECT 1 FROM admin_revoked_tokens WHERE token_hash = ?', th)) return null;
  const user = await db.get('SELECT email, name, role, active, sessions_valid_after FROM admin_users WHERE email = ?', proof.email);
  if (!user || user.active === 0 || proof.issuedAt < Number(user.sessions_valid_after || 0)) return null;
  await db.run(
    'INSERT INTO admin_sessions (token_hash, email, expires_at, created_at, user_agent) VALUES (?, ?, ?, ?, ?) ON CONFLICT DO NOTHING',
    th, user.email, proof.expiresAt, proof.issuedAt || now, 'stateless-restored',
  );
  return { email: user.email, name: user.name || 'Quản trị viên', role: user.role || 'owner' };
}

export async function revokeAdminSession(db, token) {
  if (!/^[a-f0-9]{64}$/.test(String(token || ''))) return;
  const th = tokenHash(token);
  await db.run(
    'INSERT INTO admin_revoked_tokens (token_hash, expires_at) VALUES (?, ?) ON CONFLICT (token_hash) DO UPDATE SET expires_at = excluded.expires_at',
    th, Date.now() + SESSION_TTL_MS,
  );
  await db.run('DELETE FROM admin_sessions WHERE token_hash = ?', th);
}

export async function revokeAdminSessionByPrefix(db, prefix) {
  const rows = await db.all('SELECT token_hash, expires_at FROM admin_sessions WHERE token_hash LIKE ?', `${prefix}%`);
  for (const r of rows) {
    await db.run(
      'INSERT INTO admin_revoked_tokens (token_hash, expires_at) VALUES (?, ?) ON CONFLICT (token_hash) DO UPDATE SET expires_at = excluded.expires_at',
      r.token_hash, r.expires_at,
    );
  }
  const res = await db.run('DELETE FROM admin_sessions WHERE token_hash LIKE ?', `${prefix}%`);
  return res.changes;
}

export async function listAdminUsers(db) {
  const rows = await db.all('SELECT email, name, role, active, created_at AS "createdAt" FROM admin_users ORDER BY created_at ASC, email ASC');
  return rows.map(u => ({ ...u, active: Boolean(u.active) }));
}

export async function listAdminSessions(db) {
  return db.all(
    `SELECT substr(s.token_hash, 1, 12) AS "sessionId", s.email, u.name, u.role, s.created_at AS "createdAt", s.expires_at AS "expiresAt", s.user_agent AS "userAgent"
     FROM admin_sessions s
     JOIN admin_users u ON u.email = s.email
     WHERE s.expires_at > ?
     ORDER BY s.created_at DESC`,
    Date.now(),
  );
}

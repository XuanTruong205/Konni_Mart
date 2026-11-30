import { randomBytes, scrypt, timingSafeEqual, createHash } from 'node:crypto';
import { promisify } from 'node:util';
const derive = promisify(scrypt);
const tokenHash = token => createHash('sha256').update(token).digest('hex');
const normalize = email => email.trim().toLowerCase();

export async function setAdmin(db, email, password) {
  const salt = randomBytes(16).toString('hex');
  const digest = (await derive(password, salt, 64)).toString('hex');
  db.exec('BEGIN IMMEDIATE');
  try {
    db.prepare('INSERT INTO admin_users (email, password_hash, salt) VALUES (?, ?, ?) ON CONFLICT(email) DO UPDATE SET password_hash = excluded.password_hash, salt = excluded.salt').run(normalize(email), digest, salt);
    db.prepare('DELETE FROM admin_sessions WHERE email = ?').run(normalize(email));
    db.exec('COMMIT');
  } catch(e) { db.exec('ROLLBACK'); throw e; }
}
export async function loginAdmin(db, email, password) {
  const user = db.prepare('SELECT * FROM admin_users WHERE email = ?').get(normalize(email));
  // Do the same work for unknown emails to avoid a cheap account-existence probe.
  const supplied = await derive(password, user?.salt || '00000000000000000000000000000000', 64);
  const expected = Buffer.from(user?.password_hash || '00'.repeat(64), 'hex');
  if (!timingSafeEqual(supplied, expected) || !user) return null;
  const token = randomBytes(32).toString('hex');
  const expiresAt = Date.now() + 8 * 60 * 60 * 1000;
  db.prepare('DELETE FROM admin_sessions WHERE expires_at <= ?').run(Date.now());
  db.prepare('INSERT INTO admin_sessions VALUES (?, ?, ?)').run(tokenHash(token), user.email, expiresAt);
  return { token, email: user.email, expiresAt };
}
export function findAdminSession(db, token) {
  if (!/^[a-f0-9]{64}$/.test(token)) return null;
  return db.prepare('SELECT email FROM admin_sessions WHERE token_hash = ? AND expires_at > ?').get(tokenHash(token), Date.now());
}
export function revokeAdminSession(db, token) { db.prepare('DELETE FROM admin_sessions WHERE token_hash = ?').run(tokenHash(token)); }

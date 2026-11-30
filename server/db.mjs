import { DatabaseSync } from 'node:sqlite';
import { mkdirSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { products } from './catalog.mjs';

export function openDatabase(path = './data/store.sqlite') {
  if (path !== ':memory:') mkdirSync(dirname(resolve(path)), { recursive: true });
  const db = new DatabaseSync(path);
  db.exec(`PRAGMA foreign_keys = ON; PRAGMA journal_mode = WAL; PRAGMA busy_timeout = 5000;
    CREATE TABLE IF NOT EXISTS products (id TEXT PRIMARY KEY, data TEXT NOT NULL, stock INTEGER NOT NULL CHECK(stock >= 0));
    CREATE TABLE IF NOT EXISTS sessions (token_hash TEXT PRIMARY KEY, created_at INTEGER NOT NULL);
    CREATE TABLE IF NOT EXISTS orders (id TEXT PRIMARY KEY, session_hash TEXT NOT NULL REFERENCES sessions(token_hash), request_key TEXT NOT NULL, data TEXT NOT NULL, created_at TEXT NOT NULL, UNIQUE(session_hash, request_key));`);
  const insert = db.prepare('INSERT OR IGNORE INTO products (id, data, stock) VALUES (?, ?, ?)');
  db.exec('CREATE TABLE IF NOT EXISTS audit_log (id INTEGER PRIMARY KEY, actor TEXT NOT NULL, action TEXT NOT NULL, target TEXT NOT NULL, detail TEXT NOT NULL, created_at TEXT NOT NULL)');
  db.exec('CREATE TABLE IF NOT EXISTS admin_users (email TEXT PRIMARY KEY, password_hash TEXT NOT NULL, salt TEXT NOT NULL); CREATE TABLE IF NOT EXISTS admin_sessions (token_hash TEXT PRIMARY KEY, email TEXT NOT NULL REFERENCES admin_users(email), expires_at INTEGER NOT NULL)');
  for (const p of products) insert.run(p.id, JSON.stringify(p), p.stock);
  return db;
}

export function listProducts(db) {
  return db.prepare('SELECT data, stock FROM products').all().map(row => ({ ...JSON.parse(row.data), stock: row.stock }));
}

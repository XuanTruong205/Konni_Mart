import fs from 'node:fs/promises';
import path from 'node:path';
import crypto from 'node:crypto';
import { fileURLToPath } from 'node:url';
import dotenv from 'dotenv';
import pg from 'pg';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const rootDir = path.resolve(__dirname, '..');
dotenv.config({ path: path.join(rootDir, '.env') });

const connectionString = process.env.DIRECT_DATABASE_URL || process.env.DATABASE_URL;
if (!connectionString) {
  console.error('Missing DATABASE_URL or DIRECT_DATABASE_URL in .env');
  process.exit(1);
}

const shouldReset = process.argv.includes('--reset');

function hashPassword(password) {
  const salt = crypto.randomBytes(16).toString('hex');
  const derived = crypto.scryptSync(password, salt, 64).toString('hex');
  return `scrypt$${salt}$${derived}`;
}

async function run() {
  const client = new pg.Client({
    connectionString,
    ssl: { rejectUnauthorized: false },
  });

  await client.connect();
  try {
    const migrationsDir = path.join(rootDir, 'migrations');

    if (shouldReset) {
      console.log('[migrate] --reset specified: dropping all legacy public tables...');
      const dropSql = await fs.readFile(path.join(migrationsDir, '000_drop_legacy.sql'), 'utf8');
      await client.query(dropSql);
      console.log('[migrate] Legacy tables dropped cleanly.');
    }

    await client.query(`
      CREATE TABLE IF NOT EXISTS public.schema_migrations (
        filename   TEXT PRIMARY KEY,
        applied_at TIMESTAMPTZ NOT NULL DEFAULT now()
      );
      ALTER TABLE public.schema_migrations ENABLE ROW LEVEL SECURITY;
    `);

    const files = (await fs.readdir(migrationsDir))
      .filter((f) => f.endsWith('.sql') && f !== '000_drop_legacy.sql')
      .sort();

    for (const file of files) {
      const { rowCount } = await client.query(
        'SELECT 1 FROM public.schema_migrations WHERE filename = $1',
        [file]
      );
      if (rowCount && rowCount > 0) {
        console.log(`[migrate] Skipping already-applied ${file}`);
        continue;
      }

      console.log(`[migrate] Applying ${file}...`);
      const sql = await fs.readFile(path.join(migrationsDir, file), 'utf8');
      await client.query('BEGIN');
      try {
        await client.query(sql);
        await client.query('INSERT INTO public.schema_migrations (filename) VALUES ($1)', [file]);
        await client.query('COMMIT');
        console.log(`[migrate] Applied ${file} successfully.`);
      } catch (err) {
        await client.query('ROLLBACK');
        throw err;
      }
    }

    if (!process.argv.includes('--schema-only')) {
    // Bootstrap initial Owner account idempotently
    const ownerEmail = (process.env.SEED_OWNER_EMAIL || 'owner@konnimart.vn').trim().toLowerCase();
    const ownerPassword = process.env.SEED_OWNER_PASSWORD || 'KonniAdmin2026!';
    const pwHash = hashPassword(ownerPassword);

    const ownerRes = await client.query(
      `INSERT INTO public.staff_users (
         email, full_name, password_hash, is_owner, default_landing_route, can_search_customer_phone, status
       ) VALUES ($1, 'Chủ cửa hàng Konni Mart', $2, true, '/overview', true, 'active')
       ON CONFLICT (email) DO UPDATE SET is_owner = true
       RETURNING id`,
      [ownerEmail, pwHash]
    );
    const ownerId = ownerRes.rows[0].id;

    await client.query(
      `INSERT INTO public.staff_branch_roles (staff_id, branch_id, role)
       VALUES ($1, 'konni-main', 'owner')
       ON CONFLICT DO NOTHING`,
      [ownerId]
    );

    } else { console.log('[migrate] Schema-only: owner bootstrap skipped.'); }

    // Verification summary
    const tableStats = await client.query(`
      SELECT
        COUNT(*)::int AS total_tables,
        COUNT(*) FILTER (WHERE rowsecurity = true)::int AS rls_enabled_tables
      FROM pg_tables
      WHERE schemaname = 'public'
    `);
    const branchCheck = await client.query(
      `SELECT b.id, b.name, c.confirm_sla_minutes, c.online_payment_hold_minutes, c.default_underweight_pct
       FROM public.branches b
       JOIN public.branch_operational_configs c ON c.branch_id = b.id`
    );
    const stockCheck = await client.query(
      `SELECT COUNT(*)::int AS sku_count, COALESCE(SUM(available_qty), 0)::int AS total_available
       FROM public.branch_products
       WHERE branch_id = 'konni-main'`
    );

    console.log(
      JSON.stringify(
        {
          status: 'MIGRATION_OK',
          tables: tableStats.rows[0],
          pilotBranch: branchCheck.rows[0],
          pilotInventory: stockCheck.rows[0],
        },
        null,
        2
      )
    );
  } finally {
    await client.end();
  }
}

run().catch((err) => {
  console.error('[migrate] FAILED:', err.message);
  process.exit(1);
});

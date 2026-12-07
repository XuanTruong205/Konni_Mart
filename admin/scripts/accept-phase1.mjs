import fs from 'node:fs/promises';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { spawn } from 'node:child_process';
import dotenv from 'dotenv';
import pg from 'pg';
import { branchAcceptanceDatabase } from '../tests/database-target.mjs';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
dotenv.config({ path: path.join(root, '.env') });
const env = { ...process.env };
const shared = process.argv.includes('--shared-branch');
if (shared) env.KONNI_PHASE1_SHARED_BRANCH_TEST = '1';
else delete env.KONNI_PHASE1_SHARED_BRANCH_TEST;
env.KONNI_CHECKOUT_TEST_DATABASE_URL ||= env.SUPABASE_STAGING_DB_URL;
const report = {
  checkedAt: new Date().toISOString(), status: 'not_run',
  mode: shared ? 'shared_database_scoped_branch' : 'isolated_project', isolationVerified: false, schemaVerified: false, postgresExecuted: false,
  iphoneVerified: false, deployedRuntimeVerified: false,
};
const requiredTables = [
  'branches', 'branch_operational_configs', 'categories', 'products', 'branch_products',
  'customer_sessions', 'order_requests', 'checkout_quotes', 'orders', 'order_items',
  'address_verifications', 'delivery_zones', 'delivery_slot_templates', 'delivery_slot_capacities',
  'stock_movements', 'staff_users', 'staff_sessions', 'staff_branch_roles', 'audit_logs', 'outbox_events',
];

async function run() {
  let target;
  try { target = branchAcceptanceDatabase(env); }
  catch { report.reason = 'DATABASE_ISOLATION_UNVERIFIED'; return 2; }
  if (!target) { report.reason = 'STAGING_CONFIG_REQUIRED'; return 2; }
  report.isolationVerified = !shared;
  const client = new pg.Client({ connectionString: target, ssl: { rejectUnauthorized: false }, connectionTimeoutMillis: 10000, query_timeout: 15000 });
  try {
    await client.connect();
    await client.query('BEGIN READ ONLY');
    const tables = await client.query('SELECT tablename, rowsecurity FROM pg_tables WHERE schemaname=$1 AND tablename=ANY($2::text[])', ['public', requiredTables]);
    const available = new Map(tables.rows.map(row => [row.tablename, row.rowsecurity]));
    report.missingTables = requiredTables.filter(name => !available.has(name));
    report.tablesWithoutRls = requiredTables.filter(name => available.has(name) && !available.get(name));
    if (report.missingTables.length || report.tablesWithoutRls.length) {
      report.reason = 'SCHEMA_OR_RLS_NOT_READY'; return 2;
    }
    const migrations = (await fs.readdir(path.join(root, 'migrations'))).filter(name => name.endsWith('.sql') && name !== '000_drop_legacy.sql').sort();
    const applied = await client.query('SELECT filename FROM public.schema_migrations');
    const appliedNames = new Set(applied.rows.map(row => row.filename));
    report.missingMigrations = migrations.filter(name => !appliedNames.has(name));
    if (report.missingMigrations.length) { report.reason = 'MIGRATIONS_REQUIRED_ON_STAGING'; return 2; }
    report.schemaVerified = true;
  } catch {
    // Do not serialize pg errors: connection details must never reach logs.
    report.reason = 'STAGING_CONNECTION_OR_SCHEMA_CHECK_FAILED'; return 2;
  } finally {
    await client.end().catch(() => {});
  }
  if (process.argv.includes('--preflight-only')) { report.status = 'ready'; return 0; }
  const outcome = await new Promise(resolve => {
    const child = spawn(process.execPath, ['--test', '--test-reporter=tap', 'tests/storefront-supabase.test.mjs'], {
      cwd: root, env, timeout: 180000, windowsHide: true, stdio: ['ignore', 'pipe', 'pipe'],
    });
    let output = '';
    child.stdout.on('data', chunk => { output = (output + chunk.toString()).slice(-200000); });
    child.stderr.on('data', () => {});
    child.on('error', () => resolve({ code: -1, output: '' }));
    child.on('close', code => resolve({ code, output }));
  });
  const count = name => Number(outcome.output.match(new RegExp(`^# ${name} (\\d+)\\s*$`, 'm'))?.[1] ?? -1);
  report.tests = count('tests'); report.passed = count('pass'); report.failed = count('fail'); report.skipped = count('skipped');
  report.postgresExecuted = report.tests > 0 && report.skipped === 0;
  const ok = outcome.code === 0 && report.postgresExecuted && report.passed > 0 && report.failed === 0;
  report.status = ok ? 'passed' : 'failed';
  if (!ok) report.reason = 'POSTGRES_ACCEPTANCE_FAILED_OR_SKIPPED';
  // Only bounded aggregate counts are persisted, never raw test/connection output.
  return ok ? 0 : 1;
}

let code;
try { code = await run(); }
catch { report.status = 'failed'; report.reason = 'ACCEPTANCE_RUNNER_FAILED'; code = 1; }
try {
  await fs.mkdir(path.join(root, 'test-results'), { recursive: true });
  await fs.writeFile(path.join(root, 'test-results/phase1-postgres.json'), JSON.stringify(report, null, 2) + '\n');
} catch { report.reason = 'REPORT_WRITE_FAILED'; code = 1; }
console.log(JSON.stringify(report, null, 2));
process.exitCode = code;

// Test writes are opt-in and must use a separate Supabase project, never the
// production connection implicitly loaded by server/db.mjs.
export function isolatedTestDatabase(env = process.env) {
  const target=env.KONNI_CHECKOUT_TEST_DATABASE_URL;
  if (!target || env.KONNI_TEST_DATABASE_ISOLATED !== '1') return undefined;
  function project(raw) {
    try {
      const url=new URL(raw);
      return url.hostname.match(/^db\.([a-z0-9]+)\.supabase\.co$/)?.[1]
        ?? decodeURIComponent(url.username).match(/^postgres\.([a-z0-9]+)$/)?.[1];
    } catch { return undefined; }
  }
  const selected=project(target), protectedProject=project(env.DATABASE_URL);
  if (!selected || !protectedProject || selected===protectedProject) {
    throw new Error('Test database isolation is not verified; use a separate Supabase project and keep credentials out of logs.');
  }
  return target;
}

// Explicitly authorized exception for Phase 1's self-contained branch fixture.
// Other PostgreSQL suites continue using isolatedTestDatabase.
export function branchAcceptanceDatabase(env = process.env) {
  if (env.KONNI_PHASE1_SHARED_BRANCH_TEST !== '1') return isolatedTestDatabase(env);
  try {
    const url = new URL(env.DATABASE_URL);
    if (!['postgres:', 'postgresql:'].includes(url.protocol) || !url.hostname || !url.username) throw Error();
    return env.DATABASE_URL;
  } catch {
    throw new Error('Shared branch acceptance requires a valid backend database connection; credentials are not logged.');
  }
}

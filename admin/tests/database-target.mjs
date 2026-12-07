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

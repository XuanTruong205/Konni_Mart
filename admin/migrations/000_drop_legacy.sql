-- ============================================================================
-- 000_drop_legacy.sql
-- Cleanly removes all legacy experimental SQLite-style JSON-blob tables
-- and any prior public tables before initializing Konni Mart Schema v3.
-- ============================================================================

DO $$
DECLARE
  tbl RECORD;
BEGIN
  FOR tbl IN
    SELECT tablename
    FROM pg_tables
    WHERE schemaname = 'public'
  LOOP
    EXECUTE format('DROP TABLE IF EXISTS public.%I CASCADE;', tbl.tablename);
  END LOOP;
END $$;

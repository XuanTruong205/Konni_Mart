-- Preserve the exact product profile accepted with the quote.
ALTER TABLE public.order_items ADD COLUMN IF NOT EXISTS product_profile_snapshot JSONB NOT NULL DEFAULT '{}'::jsonb;
DO $$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_constraint WHERE conname='konni_order_profile_object' AND conrelid='public.order_items'::regclass) THEN
  ALTER TABLE public.order_items ADD CONSTRAINT konni_order_profile_object CHECK(jsonb_typeof(product_profile_snapshot)='object');
 END IF;
END $$;

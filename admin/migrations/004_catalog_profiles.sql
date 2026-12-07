-- Additive product profile metadata; no seed, price, stock or CMS content changes.
ALTER TABLE public.products ADD COLUMN IF NOT EXISTS variant_label TEXT NOT NULL DEFAULT '';
ALTER TABLE public.products ADD COLUMN IF NOT EXISTS variant_attributes JSONB NOT NULL DEFAULT '{}'::jsonb;
ALTER TABLE public.products ADD COLUMN IF NOT EXISTS target_market TEXT NOT NULL DEFAULT '';
ALTER TABLE public.products ADD COLUMN IF NOT EXISTS import_channel TEXT NOT NULL DEFAULT '';
ALTER TABLE public.product_groups ADD COLUMN IF NOT EXISTS version INTEGER NOT NULL DEFAULT 1;
ALTER TABLE public.cms_revisions ADD COLUMN IF NOT EXISTS version INTEGER NOT NULL DEFAULT 1;
DO $$ BEGIN
 IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='konni_variant_attributes_object' AND conrelid='public.products'::regclass) THEN
   ALTER TABLE public.products ADD CONSTRAINT konni_variant_attributes_object CHECK (jsonb_typeof(variant_attributes)='object');
 END IF;
END $$;
CREATE UNIQUE INDEX IF NOT EXISTS konni_unique_active_variant_label
 ON public.products(product_group_id,lower(btrim(variant_label)))
 WHERE active AND product_group_id IS NOT NULL AND btrim(variant_label)<>'';

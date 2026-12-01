-- ============================================================================
-- 001_konni_mart_schema.sql
-- Konni Mart Production-Grade PostgreSQL Schema (v3 — Locked Pilot & Scale)
-- Covers:
--   A. System, Multi-Branch, Dynamic Pilot Thresholds & 8-Role Staff RBAC
--   B. Delivery Zones, Slot Templates, Blackout Dates & Daily Slot Capacities
--   C. Customers, Guest/Zalo Sessions, Saved Addresses & Address Verifications
--   D. Catalog, Variants (500g/1kg), Central Stock Ledger, Batches & Warehouse
--   E. CMS Draft/Publish/Rollback, Policy Versions, Promotions & Loyalty
--   F. Quotes, Idempotent Orders (3 Truths), Picking, Weight/Sub & Shipments
--   G. Payments, Webhooks, COD Shift Reconciliations & Accounting Periods
--   H. After-Sales Returns (Dual Approval), Refund Payouts, Tickets & Outbox
-- ============================================================================

CREATE EXTENSION IF NOT EXISTS pgcrypto;
CREATE EXTENSION IF NOT EXISTS unaccent;
CREATE EXTENSION IF NOT EXISTS pg_trgm;

-- Helper: Normalize Vietnamese strings for accent-insensitive search
CREATE OR REPLACE FUNCTION public.konni_normalize_vi(input TEXT)
RETURNS TEXT
LANGUAGE plpgsql
IMMUTABLE
PARALLEL SAFE
SET search_path = public, extensions
AS $$
BEGIN
  RETURN lower(
    regexp_replace(
      translate(unaccent(COALESCE(input, '')), 'đĐ', 'dd'),
      '\s+',
      ' ',
      'g'
    )
  );
END;
$$;

-- Helper: Auto-update updated_at column
CREATE OR REPLACE FUNCTION public.konni_touch_updated_at()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
  NEW.updated_at := now();
  RETURN NEW;
END;
$$;

-- ============================================================================
-- MODULE A: SYSTEM, BRANCHES, OPERATIONAL THRESHOLDS & STAFF RBAC
-- ============================================================================

CREATE TABLE public.branches (
  id                          TEXT PRIMARY KEY,
  code                        TEXT NOT NULL UNIQUE,
  name                        TEXT NOT NULL,
  address                     TEXT NOT NULL,
  support_phone               TEXT NOT NULL,
  lat                         NUMERIC(9,6),
  lng                         NUMERIC(9,6),
  accepting_new_orders        BOOLEAN NOT NULL DEFAULT true,
  pause_reason                TEXT NOT NULL DEFAULT '',
  manager_approval_limit_vnd  INTEGER NOT NULL DEFAULT 500000 CHECK (manager_approval_limit_vnd >= 0),
  operating_hours             JSONB NOT NULL DEFAULT '{}'::jsonb,
  is_default                  BOOLEAN NOT NULL DEFAULT false,
  active                      BOOLEAN NOT NULL DEFAULT true,
  created_at                  TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at                  TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE UNIQUE INDEX idx_branches_single_default
  ON public.branches (is_default)
  WHERE is_default = true;

CREATE TABLE public.branch_operational_configs (
  branch_id                         TEXT PRIMARY KEY REFERENCES public.branches(id) ON DELETE CASCADE,
  confirm_sla_minutes               INTEGER NOT NULL DEFAULT 10 CHECK (confirm_sla_minutes BETWEEN 1 AND 180),
  substitution_wait_minutes         INTEGER NOT NULL DEFAULT 10 CHECK (substitution_wait_minutes BETWEEN 2 AND 120),
  online_payment_hold_minutes       INTEGER NOT NULL DEFAULT 15 CHECK (online_payment_hold_minutes BETWEEN 3 AND 120),
  default_underweight_pct           NUMERIC(5,2) NOT NULL DEFAULT 5.00 CHECK (default_underweight_pct BETWEEN 0 AND 30),
  default_overweight_pct            NUMERIC(5,2) NOT NULL DEFAULT 0.00 CHECK (default_overweight_pct BETWEEN 0 AND 30),
  max_order_overage_cap_vnd         INTEGER NOT NULL DEFAULT 10000 CHECK (max_order_overage_cap_vnd >= 0),
  preserve_promo_on_store_shortage  BOOLEAN NOT NULL DEFAULT true,
  near_expiry_warn_days             SMALLINT NOT NULL DEFAULT 3 CHECK (near_expiry_warn_days >= 1),
  config_version                    INTEGER NOT NULL DEFAULT 1,
  updated_by_label                  TEXT NOT NULL DEFAULT 'system',
  updated_at                        TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE public.staff_users (
  id                          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  email                       TEXT NOT NULL UNIQUE,
  phone                       TEXT UNIQUE,
  full_name                   TEXT NOT NULL,
  password_hash               TEXT NOT NULL,
  is_owner                    BOOLEAN NOT NULL DEFAULT false,
  default_landing_route       TEXT NOT NULL DEFAULT '/overview',
  can_search_customer_phone   BOOLEAN NOT NULL DEFAULT false,
  status                      TEXT NOT NULL DEFAULT 'active'
                              CHECK (status IN ('active', 'locked', 'disabled')),
  session_version             INTEGER NOT NULL DEFAULT 1,
  last_login_at               TIMESTAMPTZ,
  created_at                  TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at                  TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE public.staff_branch_roles (
  staff_id    UUID NOT NULL REFERENCES public.staff_users(id) ON DELETE CASCADE,
  branch_id   TEXT NOT NULL REFERENCES public.branches(id) ON DELETE CASCADE,
  role        TEXT NOT NULL CHECK (role IN (
                'owner',
                'branch_manager',
                'picker',
                'warehouse',
                'shipper',
                'cskh',
                'accountant',
                'content_editor'
              )),
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (staff_id, branch_id, role)
);

CREATE TABLE public.staff_sessions (
  id                UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  token_hash        TEXT NOT NULL UNIQUE,
  staff_id          UUID NOT NULL REFERENCES public.staff_users(id) ON DELETE CASCADE,
  session_version   INTEGER NOT NULL DEFAULT 1,
  ip_address        INET,
  user_agent        TEXT,
  revoked_at        TIMESTAMPTZ,
  expires_at        TIMESTAMPTZ NOT NULL,
  created_at        TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE public.audit_logs (
  id              BIGINT PRIMARY KEY GENERATED ALWAYS AS IDENTITY,
  actor_staff_id  UUID REFERENCES public.staff_users(id) ON DELETE SET NULL,
  actor_label     TEXT NOT NULL,
  branch_id       TEXT REFERENCES public.branches(id) ON DELETE SET NULL,
  action          TEXT NOT NULL,
  target_type     TEXT NOT NULL,
  target_id       TEXT NOT NULL,
  reason          TEXT NOT NULL DEFAULT '',
  before_state    JSONB,
  after_state     JSONB,
  ip_address      INET,
  created_at      TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE public.data_export_logs (
  id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  staff_id      UUID NOT NULL REFERENCES public.staff_users(id) ON DELETE RESTRICT,
  branch_id     TEXT REFERENCES public.branches(id) ON DELETE SET NULL,
  report_type   TEXT NOT NULL,
  filters_json  JSONB NOT NULL DEFAULT '{}'::jsonb,
  row_count     INTEGER NOT NULL CHECK (row_count >= 0),
  reason        TEXT NOT NULL,
  created_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- ============================================================================
-- MODULE B: DELIVERY ZONES, SLOTS, BLACKOUT DATES & CAPACITIES
-- ============================================================================

CREATE TABLE public.delivery_zones (
  id                      UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  code                    TEXT NOT NULL UNIQUE,
  name                    TEXT NOT NULL,
  branch_id               TEXT NOT NULL REFERENCES public.branches(id) ON DELETE RESTRICT,
  district_name           TEXT NOT NULL,
  ward_keywords           TEXT[] NOT NULL DEFAULT '{}',
  base_fee_vnd            INTEGER NOT NULL DEFAULT 20000 CHECK (base_fee_vnd >= 0),
  free_ship_threshold_vnd INTEGER NOT NULL DEFAULT 299000 CHECK (free_ship_threshold_vnd >= 0),
  min_order_vnd           INTEGER NOT NULL DEFAULT 0 CHECK (min_order_vnd >= 0),
  exception_rules_json    JSONB NOT NULL DEFAULT '{}'::jsonb,
  sort_order              INTEGER NOT NULL DEFAULT 0,
  active                  BOOLEAN NOT NULL DEFAULT true,
  created_at              TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at              TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE public.delivery_slot_templates (
  id                      TEXT PRIMARY KEY,
  branch_id               TEXT NOT NULL REFERENCES public.branches(id) ON DELETE CASCADE,
  label                   TEXT NOT NULL,
  start_time              TIME NOT NULL,
  end_time                TIME NOT NULL,
  cutoff_minutes          INTEGER NOT NULL DEFAULT 30 CHECK (cutoff_minutes >= 0),
  sla_pack_before_minutes INTEGER NOT NULL DEFAULT 20 CHECK (sla_pack_before_minutes >= 0),
  default_capacity        INTEGER NOT NULL DEFAULT 20 CHECK (default_capacity >= 0),
  surcharge_vnd           INTEGER NOT NULL DEFAULT 0 CHECK (surcharge_vnd >= 0),
  sort_order              INTEGER NOT NULL DEFAULT 0,
  active                  BOOLEAN NOT NULL DEFAULT true,
  created_at              TIMESTAMPTZ NOT NULL DEFAULT now(),
  CHECK (end_time > start_time)
);

CREATE TABLE public.branch_blackout_dates (
  id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  branch_id     TEXT NOT NULL REFERENCES public.branches(id) ON DELETE CASCADE,
  blackout_date DATE NOT NULL,
  closed_slots  TEXT[], -- NULL means closed all day
  reason        TEXT NOT NULL DEFAULT '',
  created_by    UUID REFERENCES public.staff_users(id) ON DELETE SET NULL,
  created_at    TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (branch_id, blackout_date)
);

CREATE TABLE public.delivery_slot_capacities (
  id                UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  branch_id         TEXT NOT NULL REFERENCES public.branches(id) ON DELETE CASCADE,
  service_date      DATE NOT NULL,
  slot_template_id  TEXT NOT NULL REFERENCES public.delivery_slot_templates(id) ON DELETE RESTRICT,
  capacity          INTEGER NOT NULL CHECK (capacity >= 0),
  booked_count      INTEGER NOT NULL DEFAULT 0 CHECK (booked_count >= 0 AND booked_count <= capacity),
  is_closed         BOOLEAN NOT NULL DEFAULT false,
  updated_at        TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (branch_id, service_date, slot_template_id)
);

-- ============================================================================
-- MODULE C: CUSTOMERS, SESSIONS, SAVED ADDRESSES & VERIFICATIONS
-- ============================================================================

CREATE TABLE public.customers (
  id                      UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  zalo_user_id            TEXT UNIQUE,
  phone_e164              TEXT UNIQUE,
  phone_verified_at       TIMESTAMPTZ,
  full_name               TEXT NOT NULL DEFAULT '',
  avatar_url              TEXT,
  default_oos_action      TEXT NOT NULL DEFAULT 'remove_item'
                          CHECK (default_oos_action IN ('remove_item', 'substitute_preapproved', 'ask_me')),
  risk_level              TEXT NOT NULL DEFAULT 'normal'
                          CHECK (risk_level IN ('normal', 'watch', 'cod_blocked')),
  internal_tags           TEXT[] NOT NULL DEFAULT '{}',
  internal_note           TEXT NOT NULL DEFAULT '',
  zalo_followed_oa        BOOLEAN NOT NULL DEFAULT false,
  created_at              TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at              TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE public.customer_sessions (
  id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  token_hash    TEXT NOT NULL UNIQUE,
  customer_id   UUID REFERENCES public.customers(id) ON DELETE SET NULL,
  channel       TEXT NOT NULL CHECK (channel IN ('zalo_mini_app', 'web_mobile', 'web_desktop')),
  zalo_app_id   TEXT,
  device_info   JSONB NOT NULL DEFAULT '{}'::jsonb,
  expires_at    TIMESTAMPTZ NOT NULL,
  last_seen_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
  created_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE public.customer_addresses (
  id                UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  customer_id       UUID NOT NULL REFERENCES public.customers(id) ON DELETE CASCADE,
  label             TEXT NOT NULL DEFAULT 'Nhà riêng',
  recipient_name    TEXT NOT NULL,
  recipient_phone   TEXT NOT NULL,
  street_line       TEXT NOT NULL,
  ward_name         TEXT NOT NULL,
  district_name     TEXT NOT NULL,
  province_name     TEXT NOT NULL DEFAULT 'TP. Hồ Chí Minh',
  lat               NUMERIC(9,6),
  lng               NUMERIC(9,6),
  delivery_zone_id  UUID REFERENCES public.delivery_zones(id) ON DELETE SET NULL,
  delivery_note     TEXT NOT NULL DEFAULT '',
  is_default        BOOLEAN NOT NULL DEFAULT false,
  created_at        TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at        TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE public.address_verifications (
  id                    UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  customer_session_id   UUID REFERENCES public.customer_sessions(id) ON DELETE CASCADE,
  raw_address           TEXT NOT NULL,
  normalized_address    TEXT NOT NULL,
  confidence            TEXT NOT NULL CHECK (confidence IN ('exact', 'ambiguous', 'out_of_zone')),
  candidate_suggestions JSONB NOT NULL DEFAULT '[]'::jsonb,
  delivery_zone_id      UUID REFERENCES public.delivery_zones(id) ON DELETE SET NULL,
  branch_id             TEXT REFERENCES public.branches(id) ON DELETE SET NULL,
  expires_at            TIMESTAMPTZ NOT NULL,
  created_at            TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- ============================================================================
-- MODULE D: CATALOG, VARIANTS, CENTRAL STOCK LEDGER, BATCHES & WAREHOUSE
-- ============================================================================

CREATE TABLE public.categories (
  id                        TEXT PRIMARY KEY,
  parent_id                 TEXT REFERENCES public.categories(id) ON DELETE SET NULL,
  name                      TEXT NOT NULL,
  subtitle                  TEXT NOT NULL DEFAULT '',
  image_url                 TEXT NOT NULL DEFAULT '',
  fresh_claim_window_hours  INTEGER NOT NULL DEFAULT 24 CHECK (fresh_claim_window_hours > 0),
  sort_order                INTEGER NOT NULL DEFAULT 0,
  active                    BOOLEAN NOT NULL DEFAULT true,
  created_at                TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at                TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE public.product_groups (
  id            TEXT PRIMARY KEY,
  category_id   TEXT NOT NULL REFERENCES public.categories(id) ON DELETE RESTRICT,
  name          TEXT NOT NULL,
  brand         TEXT NOT NULL DEFAULT '',
  description   TEXT NOT NULL DEFAULT '',
  created_at    TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE public.suppliers (
  id              TEXT PRIMARY KEY,
  name            TEXT NOT NULL,
  tax_code        TEXT,
  contact_name    TEXT NOT NULL DEFAULT '',
  phone           TEXT NOT NULL DEFAULT '',
  email           TEXT NOT NULL DEFAULT '',
  address         TEXT NOT NULL DEFAULT '',
  payment_terms   TEXT NOT NULL DEFAULT 'COD',
  active          BOOLEAN NOT NULL DEFAULT true,
  note            TEXT NOT NULL DEFAULT '',
  created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at      TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE public.products (
  id                      TEXT PRIMARY KEY,
  product_group_id        TEXT REFERENCES public.product_groups(id) ON DELETE SET NULL,
  sku_code                TEXT NOT NULL UNIQUE,
  barcode                 TEXT UNIQUE,
  category_id             TEXT NOT NULL REFERENCES public.categories(id) ON DELETE RESTRICT,
  name                    TEXT NOT NULL,
  original_import_name    TEXT NOT NULL DEFAULT '',
  name_unaccent           TEXT NOT NULL DEFAULT '',
  search_synonyms         TEXT[] NOT NULL DEFAULT '{}',
  brand                   TEXT NOT NULL DEFAULT '',
  origin                  TEXT NOT NULL DEFAULT '',
  unit_label              TEXT NOT NULL,
  import_unit_label       TEXT NOT NULL DEFAULT '',
  import_pack_size        INTEGER NOT NULL DEFAULT 1 CHECK (import_pack_size >= 1),

  -- Unit vs Weighted Produce
  sale_mode               TEXT NOT NULL DEFAULT 'unit'
                          CHECK (sale_mode IN ('unit', 'weight')),
  price_per_kg_vnd        INTEGER CHECK (price_per_kg_vnd IS NULL OR price_per_kg_vnd >= 0),
  estimated_weight_grams  INTEGER CHECK (estimated_weight_grams IS NULL OR estimated_weight_grams > 0),
  net_weight_grams        INTEGER CHECK (net_weight_grams IS NULL OR net_weight_grams > 0),
  max_qty_per_order       INTEGER NOT NULL DEFAULT 50 CHECK (max_qty_per_order > 0),

  -- Cold-chain & Substitution Safety
  storage_mode            TEXT NOT NULL DEFAULT 'ambient'
                          CHECK (storage_mode IN ('ambient', 'chilled', 'frozen')),
  storage_instructions    TEXT NOT NULL DEFAULT '',
  substitution_policy     TEXT NOT NULL DEFAULT 'standard'
                          CHECK (substitution_policy IN (
                            'standard',
                            'explicit_customer_approval_only',
                            'no_substitution'
                          )),

  -- Base Pricing
  base_price_vnd          INTEGER NOT NULL CHECK (base_price_vnd >= 0),
  compare_at_price_vnd    INTEGER NOT NULL CHECK (compare_at_price_vnd >= 0),
  price_version           BIGINT NOT NULL DEFAULT 1,

  image_url               TEXT NOT NULL,
  gallery_urls            TEXT[] NOT NULL DEFAULT '{}',
  description             TEXT NOT NULL DEFAULT '',
  tags                    TEXT[] NOT NULL DEFAULT '{}',
  rating_avg              NUMERIC(3,2) NOT NULL DEFAULT 5.00 CHECK (rating_avg BETWEEN 0 AND 5),
  rating_count            INTEGER NOT NULL DEFAULT 0 CHECK (rating_count >= 0),
  active                  BOOLEAN NOT NULL DEFAULT true,
  created_at              TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at              TIMESTAMPTZ NOT NULL DEFAULT now(),

  CONSTRAINT chk_weight_product_fields CHECK (
    sale_mode = 'unit'
    OR (price_per_kg_vnd IS NOT NULL AND price_per_kg_vnd > 0 AND estimated_weight_grams IS NOT NULL AND estimated_weight_grams > 0)
  )
);

CREATE OR REPLACE FUNCTION public.konni_sync_product_search()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
  NEW.name_unaccent := public.konni_normalize_vi(
    NEW.name || ' ' || NEW.original_import_name || ' ' || NEW.brand || ' ' || NEW.sku_code
  );
  NEW.updated_at := now();
  RETURN NEW;
END;
$$;

CREATE TRIGGER trg_products_sync_search
  BEFORE INSERT OR UPDATE ON public.products
  FOR EACH ROW
  EXECUTE FUNCTION public.konni_sync_product_search();

CREATE TABLE public.branch_products (
  branch_id             TEXT NOT NULL REFERENCES public.branches(id) ON DELETE CASCADE,
  product_id            TEXT NOT NULL REFERENCES public.products(id) ON DELETE CASCADE,

  regular_price_vnd     INTEGER CHECK (regular_price_vnd IS NULL OR regular_price_vnd >= 0),
  promo_price_vnd       INTEGER CHECK (promo_price_vnd IS NULL OR promo_price_vnd >= 0),
  price_version         BIGINT NOT NULL DEFAULT 1,

  -- Central Stock Ledger (Policy Section 1 & 2)
  on_hand_qty           INTEGER NOT NULL DEFAULT 0 CHECK (on_hand_qty >= 0),
  reserved_qty          INTEGER NOT NULL DEFAULT 0 CHECK (reserved_qty >= 0),
  quarantined_qty       INTEGER NOT NULL DEFAULT 0 CHECK (quarantined_qty >= 0),
  damaged_qty           INTEGER NOT NULL DEFAULT 0 CHECK (damaged_qty >= 0),
  online_buffer_qty     INTEGER NOT NULL DEFAULT 0 CHECK (online_buffer_qty >= 0),

  CONSTRAINT chk_branch_stock_never_negative
    CHECK (on_hand_qty >= reserved_qty + quarantined_qty),

  available_qty         INTEGER GENERATED ALWAYS AS (
    on_hand_qty - reserved_qty - quarantined_qty
  ) STORED,

  online_available_qty  INTEGER GENERATED ALWAYS AS (
    GREATEST(on_hand_qty - reserved_qty - quarantined_qty - online_buffer_qty, 0)
  ) STORED,

  -- POS Channel Split Mode (when counter POS is offline / not yet realtime)
  allocation_mode       TEXT NOT NULL DEFAULT 'shared'
                        CHECK (allocation_mode IN ('shared', 'channel_split')),
  online_pool_cap_qty   INTEGER CHECK (online_pool_cap_qty IS NULL OR online_pool_cap_qty >= 0),
  online_pool_used_qty  INTEGER NOT NULL DEFAULT 0 CHECK (online_pool_used_qty >= 0),
  CONSTRAINT chk_online_pool_within_cap
    CHECK (allocation_mode = 'shared' OR online_pool_cap_qty IS NULL OR online_pool_used_qty <= online_pool_cap_qty),

  reorder_point         INTEGER NOT NULL DEFAULT 5 CHECK (reorder_point >= 0),
  shelf_location        TEXT NOT NULL DEFAULT '',
  is_selling            BOOLEAN NOT NULL DEFAULT true,
  updated_at            TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (branch_id, product_id)
);

CREATE TABLE public.product_price_schedules (
  id                    UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  product_id            TEXT NOT NULL REFERENCES public.products(id) ON DELETE CASCADE,
  branch_id             TEXT REFERENCES public.branches(id) ON DELETE CASCADE,
  scheduled_price_vnd   INTEGER NOT NULL CHECK (scheduled_price_vnd >= 0),
  compare_at_price_vnd  INTEGER CHECK (compare_at_price_vnd IS NULL OR compare_at_price_vnd >= 0),
  starts_at             TIMESTAMPTZ NOT NULL,
  ends_at               TIMESTAMPTZ,
  status                TEXT NOT NULL DEFAULT 'scheduled'
                        CHECK (status IN ('scheduled', 'active', 'ended', 'cancelled')),
  reason                TEXT NOT NULL DEFAULT '',
  created_by            UUID REFERENCES public.staff_users(id) ON DELETE SET NULL,
  created_at            TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE public.inventory_batches (
  id                      UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  branch_id               TEXT NOT NULL REFERENCES public.branches(id) ON DELETE RESTRICT,
  product_id              TEXT NOT NULL REFERENCES public.products(id) ON DELETE RESTRICT,
  batch_code              TEXT NOT NULL,
  supplier_id             TEXT REFERENCES public.suppliers(id) ON DELETE SET NULL,
  storage_mode            TEXT NOT NULL DEFAULT 'chilled'
                          CHECK (storage_mode IN ('ambient', 'chilled', 'frozen')),
  status                  TEXT NOT NULL DEFAULT 'sellable'
                          CHECK (status IN ('sellable', 'quarantined', 'expired', 'disposed')),
  received_at             TIMESTAMPTZ NOT NULL DEFAULT now(),
  expires_at              TIMESTAMPTZ NOT NULL,
  near_expiry_warn_days   SMALLINT NOT NULL DEFAULT 3 CHECK (near_expiry_warn_days >= 1),
  initial_qty             INTEGER NOT NULL CHECK (initial_qty > 0),
  remaining_qty           INTEGER NOT NULL CHECK (remaining_qty >= 0 AND remaining_qty <= initial_qty),
  unit_cost_vnd           INTEGER NOT NULL DEFAULT 0 CHECK (unit_cost_vnd >= 0),
  markdown_pct            SMALLINT NOT NULL DEFAULT 0 CHECK (markdown_pct BETWEEN 0 AND 90),
  note                    TEXT NOT NULL DEFAULT '',
  created_at              TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (branch_id, product_id, batch_code)
);

CREATE TABLE public.inventory_documents (
  id                        TEXT PRIMARY KEY,
  doc_type                  TEXT NOT NULL CHECK (doc_type IN (
                              'receipt',
                              'issue',
                              'adjustment',
                              'stocktake',
                              'transfer_out',
                              'transfer_in',
                              'disposal',
                              'channel_pool_transfer'
                            )),
  branch_id                 TEXT NOT NULL REFERENCES public.branches(id) ON DELETE RESTRICT,
  counterparty_branch_id    TEXT REFERENCES public.branches(id) ON DELETE RESTRICT,
  linked_transfer_doc_id    TEXT REFERENCES public.inventory_documents(id) ON DELETE SET NULL,
  status                    TEXT NOT NULL DEFAULT 'draft'
                            CHECK (status IN ('draft', 'in_transit', 'pending_reconcile', 'pending_approval', 'posted', 'cancelled')),
  snapshot_started_at       TIMESTAMPTZ,
  reason                    TEXT NOT NULL,
  attachment_urls           TEXT[] NOT NULL DEFAULT '{}',
  total_variance_vnd        BIGINT NOT NULL DEFAULT 0,
  created_by                UUID REFERENCES public.staff_users(id) ON DELETE SET NULL,
  approved_by               UUID REFERENCES public.staff_users(id) ON DELETE SET NULL,
  created_at                TIMESTAMPTZ NOT NULL DEFAULT now(),
  posted_at                 TIMESTAMPTZ
);

CREATE TABLE public.inventory_document_items (
  id                      UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  document_id             TEXT NOT NULL REFERENCES public.inventory_documents(id) ON DELETE CASCADE,
  product_id              TEXT NOT NULL REFERENCES public.products(id) ON DELETE RESTRICT,
  batch_id                UUID REFERENCES public.inventory_batches(id) ON DELETE SET NULL,
  system_qty_at_start     INTEGER,
  counted_or_moved_qty    INTEGER NOT NULL,
  concurrent_order_delta  INTEGER NOT NULL DEFAULT 0,
  final_delta_qty         INTEGER NOT NULL,
  unit_cost_vnd           INTEGER NOT NULL DEFAULT 0 CHECK (unit_cost_vnd >= 0),
  note                    TEXT NOT NULL DEFAULT ''
);

CREATE TABLE public.stock_movements (
  id                BIGINT PRIMARY KEY GENERATED ALWAYS AS IDENTITY,
  idempotency_key   TEXT UNIQUE,
  branch_id         TEXT NOT NULL REFERENCES public.branches(id) ON DELETE RESTRICT,
  product_id        TEXT NOT NULL REFERENCES public.products(id) ON DELETE RESTRICT,
  batch_id          UUID REFERENCES public.inventory_batches(id) ON DELETE SET NULL,
  bucket            TEXT NOT NULL CHECK (bucket IN ('on_hand', 'reserved', 'quarantined', 'damaged', 'online_pool')),
  movement_type     TEXT NOT NULL,
  qty_delta         INTEGER NOT NULL,
  on_hand_after     INTEGER NOT NULL,
  reserved_after    INTEGER NOT NULL,
  quarantined_after INTEGER NOT NULL,
  available_after   INTEGER NOT NULL,
  unit_cost_vnd     INTEGER NOT NULL DEFAULT 0 CHECK (unit_cost_vnd >= 0),
  reference_type    TEXT NOT NULL,
  reference_id      TEXT NOT NULL,
  reason            TEXT NOT NULL DEFAULT '',
  actor_staff_id    UUID REFERENCES public.staff_users(id) ON DELETE SET NULL,
  actor_label       TEXT NOT NULL,
  created_at        TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE public.purchase_orders (
  id              TEXT PRIMARY KEY,
  supplier_id     TEXT NOT NULL REFERENCES public.suppliers(id) ON DELETE RESTRICT,
  branch_id       TEXT NOT NULL REFERENCES public.branches(id) ON DELETE RESTRICT,
  status          TEXT NOT NULL DEFAULT 'draft'
                  CHECK (status IN ('draft', 'ordered', 'partially_received', 'received', 'cancelled')),
  total_cost_vnd  BIGINT NOT NULL DEFAULT 0 CHECK (total_cost_vnd >= 0),
  paid_amount_vnd BIGINT NOT NULL DEFAULT 0 CHECK (paid_amount_vnd >= 0),
  expected_at     TIMESTAMPTZ,
  note            TEXT NOT NULL DEFAULT '',
  created_by      UUID REFERENCES public.staff_users(id) ON DELETE SET NULL,
  created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
  received_at     TIMESTAMPTZ
);

CREATE TABLE public.purchase_order_items (
  id                UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  purchase_order_id TEXT NOT NULL REFERENCES public.purchase_orders(id) ON DELETE CASCADE,
  product_id        TEXT NOT NULL REFERENCES public.products(id) ON DELETE RESTRICT,
  ordered_qty       INTEGER NOT NULL CHECK (ordered_qty > 0),
  received_qty      INTEGER NOT NULL DEFAULT 0 CHECK (received_qty >= 0),
  rejected_qty      INTEGER NOT NULL DEFAULT 0 CHECK (rejected_qty >= 0),
  unit_cost_vnd     INTEGER NOT NULL CHECK (unit_cost_vnd >= 0)
);

-- ============================================================================
-- MODULE E: CMS REVISIONS, POLICIES, PROMOTIONS & LOYALTY
-- ============================================================================

CREATE TABLE public.cms_revisions (
  id                  BIGINT PRIMARY KEY GENERATED ALWAYS AS IDENTITY,
  branch_id           TEXT REFERENCES public.branches(id) ON DELETE CASCADE,
  status              TEXT NOT NULL DEFAULT 'draft'
                      CHECK (status IN ('draft', 'published', 'archived')),
  title_note          TEXT NOT NULL DEFAULT '',
  content_json        JSONB NOT NULL,
  rolled_back_from_id BIGINT REFERENCES public.cms_revisions(id) ON DELETE SET NULL,
  created_by          UUID REFERENCES public.staff_users(id) ON DELETE SET NULL,
  published_by        UUID REFERENCES public.staff_users(id) ON DELETE SET NULL,
  created_at          TIMESTAMPTZ NOT NULL DEFAULT now(),
  published_at        TIMESTAMPTZ
);

CREATE UNIQUE INDEX idx_cms_revisions_single_published
  ON public.cms_revisions ((COALESCE(branch_id, '__GLOBAL__')))
  WHERE status = 'published';

CREATE TABLE public.policy_versions (
  id                UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  policy_type       TEXT NOT NULL CHECK (policy_type IN ('delivery', 'return_refund', 'privacy', 'weight_substitution')),
  version_number    INTEGER NOT NULL CHECK (version_number >= 1),
  status            TEXT NOT NULL DEFAULT 'draft'
                    CHECK (status IN ('draft', 'published', 'archived')),
  title             TEXT NOT NULL,
  content_markdown  TEXT NOT NULL,
  rules_json        JSONB NOT NULL DEFAULT '{}'::jsonb,
  effective_from    TIMESTAMPTZ,
  created_by        UUID REFERENCES public.staff_users(id) ON DELETE SET NULL,
  created_at        TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (policy_type, version_number)
);

CREATE UNIQUE INDEX idx_policy_versions_single_published
  ON public.policy_versions (policy_type)
  WHERE status = 'published';

CREATE TABLE public.promotions (
  code                      TEXT PRIMARY KEY,
  title                     TEXT NOT NULL,
  description               TEXT NOT NULL DEFAULT '',
  promo_type                TEXT NOT NULL CHECK (promo_type IN ('percent', 'fixed', 'freeship')),
  percent_off               SMALLINT NOT NULL DEFAULT 0 CHECK (percent_off BETWEEN 0 AND 100),
  fixed_amount_vnd          INTEGER NOT NULL DEFAULT 0 CHECK (fixed_amount_vnd >= 0),
  min_subtotal_vnd          INTEGER NOT NULL DEFAULT 0 CHECK (min_subtotal_vnd >= 0),
  max_discount_vnd          INTEGER NOT NULL DEFAULT 0 CHECK (max_discount_vnd >= 0),
  stackable_with_freeship   BOOLEAN NOT NULL DEFAULT false,
  stackable_with_points     BOOLEAN NOT NULL DEFAULT true,
  exclude_discounted_items  BOOLEAN NOT NULL DEFAULT false,
  applicable_branch_ids     TEXT[],
  applicable_category_ids   TEXT[],
  applicable_product_ids    TEXT[],
  max_total_uses            INTEGER CHECK (max_total_uses IS NULL OR max_total_uses > 0),
  used_count                INTEGER NOT NULL DEFAULT 0
                            CHECK (used_count >= 0 AND (max_total_uses IS NULL OR used_count <= max_total_uses)),
  max_uses_per_customer     INTEGER CHECK (max_uses_per_customer IS NULL OR max_uses_per_customer > 0),
  budget_cap_vnd            BIGINT CHECK (budget_cap_vnd IS NULL OR budget_cap_vnd > 0),
  budget_spent_vnd          BIGINT NOT NULL DEFAULT 0
                            CHECK (budget_spent_vnd >= 0 AND (budget_cap_vnd IS NULL OR budget_spent_vnd <= budget_cap_vnd)),
  starts_at                 TIMESTAMPTZ,
  expires_at                TIMESTAMPTZ,
  active                    BOOLEAN NOT NULL DEFAULT true,
  created_at                TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at                TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE public.loyalty_tiers (
  id                      TEXT PRIMARY KEY,
  name                    TEXT NOT NULL,
  min_lifetime_spend_vnd  BIGINT NOT NULL DEFAULT 0 CHECK (min_lifetime_spend_vnd >= 0),
  earn_multiplier         NUMERIC(4,2) NOT NULL DEFAULT 1.00 CHECK (earn_multiplier > 0),
  sort_order              SMALLINT NOT NULL DEFAULT 0
);

CREATE TABLE public.loyalty_accounts (
  customer_id         UUID PRIMARY KEY REFERENCES public.customers(id) ON DELETE CASCADE,
  tier_id             TEXT NOT NULL REFERENCES public.loyalty_tiers(id) DEFAULT 'member',
  points_balance      INTEGER NOT NULL DEFAULT 0 CHECK (points_balance >= 0),
  lifetime_spent_vnd  BIGINT NOT NULL DEFAULT 0 CHECK (lifetime_spent_vnd >= 0),
  updated_at          TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- ============================================================================
-- MODULE F: QUOTES, ORDERS (3 TRUTHS), PICKING, SUBSTITUTIONS & SHIPMENTS
-- ============================================================================

CREATE TABLE public.checkout_quotes (
  id                      UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  fingerprint             TEXT NOT NULL UNIQUE,
  buyer_session_id        UUID NOT NULL REFERENCES public.customer_sessions(id) ON DELETE CASCADE,
  buyer_customer_id       UUID REFERENCES public.customers(id) ON DELETE SET NULL,
  branch_id               TEXT NOT NULL REFERENCES public.branches(id) ON DELETE CASCADE,
  fulfillment_method      TEXT NOT NULL DEFAULT 'delivery'
                          CHECK (fulfillment_method IN ('delivery', 'counter_pickup')),
  delivery_zone_id        UUID REFERENCES public.delivery_zones(id) ON DELETE SET NULL,
  slot_capacity_id        UUID REFERENCES public.delivery_slot_capacities(id) ON DELETE SET NULL,
  items_snapshot          JSONB NOT NULL,
  default_oos_action      TEXT NOT NULL DEFAULT 'remove_item'
                          CHECK (default_oos_action IN ('remove_item', 'substitute_preapproved', 'ask_me')),
  allow_underweight_pct   NUMERIC(5,2) NOT NULL DEFAULT 5.00,
  allow_overweight_pct    NUMERIC(5,2) NOT NULL DEFAULT 0.00,
  order_overage_cap_vnd   INTEGER NOT NULL DEFAULT 0 CHECK (order_overage_cap_vnd >= 0),
  promo_code              TEXT REFERENCES public.promotions(code) ON DELETE SET NULL,
  subtotal_vnd            INTEGER NOT NULL CHECK (subtotal_vnd >= 0),
  promo_discount_vnd      INTEGER NOT NULL DEFAULT 0 CHECK (promo_discount_vnd >= 0),
  points_redeemed         INTEGER NOT NULL DEFAULT 0 CHECK (points_redeemed >= 0),
  points_discount_vnd     INTEGER NOT NULL DEFAULT 0 CHECK (points_discount_vnd >= 0),
  shipping_fee_vnd        INTEGER NOT NULL DEFAULT 0 CHECK (shipping_fee_vnd >= 0),
  payable_vnd             INTEGER NOT NULL CHECK (payable_vnd >= 0),
  freeship_qualified      BOOLEAN NOT NULL DEFAULT false,
  promo_qualified         BOOLEAN NOT NULL DEFAULT false,
  expires_at              TIMESTAMPTZ NOT NULL,
  created_at              TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE public.orders (
  id                            TEXT PRIMARY KEY CHECK (id ~ '^KM[0-9]{6}-[0-9]+$'),
  order_number                  BIGINT GENERATED ALWAYS AS IDENTITY UNIQUE,
  branch_id                     TEXT NOT NULL REFERENCES public.branches(id) ON DELETE RESTRICT,
  source_channel                TEXT NOT NULL DEFAULT 'zalo_mini_app'
                                CHECK (source_channel IN ('zalo_mini_app', 'web', 'counter_pos')),
  fulfillment_method            TEXT NOT NULL DEFAULT 'delivery'
                                CHECK (fulfillment_method IN ('delivery', 'counter_pickup')),

  -- Buyer (owner of history & points) strictly separated from Recipient
  buyer_customer_id             UUID REFERENCES public.customers(id) ON DELETE SET NULL,
  buyer_session_id              UUID REFERENCES public.customer_sessions(id) ON DELETE SET NULL,
  recipient_name                TEXT NOT NULL,
  recipient_phone               TEXT NOT NULL,
  delivery_address              TEXT NOT NULL,
  delivery_note                 TEXT NOT NULL DEFAULT '',
  delivery_zone_id              UUID REFERENCES public.delivery_zones(id) ON DELETE SET NULL,
  slot_capacity_id              UUID REFERENCES public.delivery_slot_capacities(id) ON DELETE SET NULL,
  initial_recipient_snapshot    JSONB NOT NULL,
  current_recipient_snapshot    JSONB NOT NULL,

  -- 5 Independent Operational Status Axes
  order_status                  TEXT NOT NULL DEFAULT 'pending'
                                CHECK (order_status IN ('pending', 'confirmed', 'cancel_requested', 'completed', 'cancelled')),
  fulfillment_status            TEXT NOT NULL DEFAULT 'unassigned'
                                CHECK (fulfillment_status IN (
                                  'unassigned',
                                  'picking',
                                  'awaiting_customer',
                                  'packed',
                                  'out_for_delivery',
                                  'delivered',
                                  'delivery_failed',
                                  'returned_to_branch'
                                )),
  payment_method                TEXT NOT NULL DEFAULT 'cod'
                                CHECK (payment_method IN ('cod', 'vietqr_sepay', 'zalopay', 'momo', 'counter_cash', 'counter_transfer')),
  payment_status                TEXT NOT NULL DEFAULT 'unpaid'
                                CHECK (payment_status IN (
                                  'unpaid',
                                  'pending_online',
                                  'paid',
                                  'partially_paid',
                                  'refund_pending',
                                  'partially_refunded',
                                  'refunded'
                                )),
  cod_reconciliation_status     TEXT NOT NULL DEFAULT 'not_applicable'
                                CHECK (cod_reconciliation_status IN (
                                  'not_applicable',
                                  'pending_collection',
                                  'collected_unreconciled',
                                  'variance_open',
                                  'reconciled'
                                )),
  aftersales_status             TEXT NOT NULL DEFAULT 'none'
                                CHECK (aftersales_status IN (
                                  'none',
                                  'ticket_open',
                                  'return_pending',
                                  'approved_awaiting_payout',
                                  'resolved'
                                )),

  -- Customer Agreements at Commit (Weight & OOS)
  default_oos_action            TEXT NOT NULL DEFAULT 'remove_item'
                                CHECK (default_oos_action IN ('remove_item', 'substitute_preapproved', 'ask_me')),
  allow_underweight_pct         NUMERIC(5,2) NOT NULL DEFAULT 5.00,
  allow_overweight_pct          NUMERIC(5,2) NOT NULL DEFAULT 0.00,
  order_overage_cap_vnd         INTEGER NOT NULL DEFAULT 0 CHECK (order_overage_cap_vnd >= 0),
  freeship_qualified_at_commit  BOOLEAN NOT NULL DEFAULT false,
  promo_qualified_at_commit     BOOLEAN NOT NULL DEFAULT false,
  promo_code                    TEXT REFERENCES public.promotions(code) ON DELETE SET NULL,
  agreed_policy_snapshot        JSONB NOT NULL DEFAULT '{}'::jsonb,

  -- TRUTH 1: What Customer Agreed to Buy
  agreed_subtotal_vnd           INTEGER NOT NULL CHECK (agreed_subtotal_vnd >= 0),
  agreed_discount_vnd           INTEGER NOT NULL DEFAULT 0 CHECK (agreed_discount_vnd >= 0),
  agreed_points_redeemed        INTEGER NOT NULL DEFAULT 0 CHECK (agreed_points_redeemed >= 0),
  agreed_points_discount_vnd    INTEGER NOT NULL DEFAULT 0 CHECK (agreed_points_discount_vnd >= 0),
  agreed_shipping_vnd           INTEGER NOT NULL DEFAULT 0 CHECK (agreed_shipping_vnd >= 0),
  agreed_payable_vnd            INTEGER NOT NULL CHECK (agreed_payable_vnd >= 0),

  -- TRUTH 2: What Store Actually Fulfilled / Delivered
  fulfilled_subtotal_vnd        INTEGER NOT NULL CHECK (fulfilled_subtotal_vnd >= 0),
  final_discount_vnd            INTEGER NOT NULL DEFAULT 0 CHECK (final_discount_vnd >= 0),
  final_points_discount_vnd     INTEGER NOT NULL DEFAULT 0 CHECK (final_points_discount_vnd >= 0),
  final_shipping_vnd            INTEGER NOT NULL DEFAULT 0 CHECK (final_shipping_vnd >= 0),
  final_payable_vnd             INTEGER NOT NULL CHECK (final_payable_vnd >= 0),

  -- TRUTH 3: What Customer Actually Paid / Needs Adjustment
  paid_total_vnd                INTEGER NOT NULL DEFAULT 0 CHECK (paid_total_vnd >= 0),
  refunded_total_vnd            INTEGER NOT NULL DEFAULT 0 CHECK (refunded_total_vnd >= 0 AND refunded_total_vnd <= paid_total_vnd),
  collect_more_due_vnd          INTEGER GENERATED ALWAYS AS (
    GREATEST(final_payable_vnd - (paid_total_vnd - refunded_total_vnd), 0)
  ) STORED,
  refund_due_vnd                INTEGER GENERATED ALWAYS AS (
    GREATEST((paid_total_vnd - refunded_total_vnd) - final_payable_vnd, 0)
  ) STORED,
  points_awarded                INTEGER NOT NULL DEFAULT 0 CHECK (points_awarded >= 0),

  -- SLA & Honest Delivery Promise Tracking
  confirm_due_at                TIMESTAMPTZ NOT NULL,
  online_payment_expires_at     TIMESTAMPTZ,
  pack_due_at                   TIMESTAMPTZ NOT NULL,
  initial_promised_start_at     TIMESTAMPTZ,
  initial_promised_end_at       TIMESTAMPTZ,
  customer_agreed_start_at      TIMESTAMPTZ,
  customer_agreed_end_at        TIMESTAMPTZ,
  actual_delivered_at           TIMESTAMPTZ,

  assigned_picker_id            UUID REFERENCES public.staff_users(id) ON DELETE SET NULL,
  assigned_shipper_id           UUID REFERENCES public.staff_users(id) ON DELETE SET NULL,
  issue_flags                   TEXT[] NOT NULL DEFAULT '{}',
  cancel_reason                 TEXT,
  cancelled_by_type             TEXT CHECK (cancelled_by_type IS NULL OR cancelled_by_type IN ('customer', 'staff', 'system')),
  version                       INTEGER NOT NULL DEFAULT 1,

  confirmed_at                  TIMESTAMPTZ,
  packed_at                     TIMESTAMPTZ,
  completed_at                  TIMESTAMPTZ,
  cancelled_at                  TIMESTAMPTZ,
  created_at                    TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at                    TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE public.order_requests (
  id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  buyer_session_id    UUID NOT NULL REFERENCES public.customer_sessions(id) ON DELETE CASCADE,
  idempotency_key     TEXT NOT NULL,
  contract_version    SMALLINT NOT NULL DEFAULT 1 CHECK (contract_version >= 1),
  payload_hash        TEXT NOT NULL,
  order_id            TEXT REFERENCES public.orders(id) ON DELETE SET NULL,
  response_status     SMALLINT NOT NULL,
  created_at          TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (buyer_session_id, idempotency_key)
);

CREATE TABLE public.session_order_claims (
  id                UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  buyer_session_id  UUID NOT NULL REFERENCES public.customer_sessions(id) ON DELETE CASCADE,
  customer_id       UUID NOT NULL REFERENCES public.customers(id) ON DELETE CASCADE,
  order_id          TEXT NOT NULL UNIQUE REFERENCES public.orders(id) ON DELETE CASCADE,
  claimed_at        TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE public.order_items (
  id                              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  order_id                        TEXT NOT NULL REFERENCES public.orders(id) ON DELETE CASCADE,
  line_no                         SMALLINT NOT NULL,
  product_id                      TEXT NOT NULL REFERENCES public.products(id) ON DELETE RESTRICT,
  sku_snapshot                    TEXT NOT NULL,
  product_name_snapshot           TEXT NOT NULL,
  unit_label_snapshot             TEXT NOT NULL,
  image_url_snapshot              TEXT NOT NULL,
  sale_mode                       TEXT NOT NULL CHECK (sale_mode IN ('unit', 'weight')),
  storage_mode                    TEXT NOT NULL CHECK (storage_mode IN ('ambient', 'chilled', 'frozen')),
  substitution_policy_snapshot    TEXT NOT NULL DEFAULT 'standard',

  -- TRUTH 1: Customer Agreed Line
  is_must_have                    BOOLEAN NOT NULL DEFAULT false,
  ordered_qty                     INTEGER NOT NULL CHECK (ordered_qty > 0),
  ordered_grams                   INTEGER CHECK (ordered_grams IS NULL OR ordered_grams > 0),
  agreed_unit_price_vnd           INTEGER NOT NULL CHECK (agreed_unit_price_vnd >= 0),
  agreed_price_per_kg_vnd         INTEGER CHECK (agreed_price_per_kg_vnd IS NULL OR agreed_price_per_kg_vnd >= 0),
  agreed_line_total_vnd           INTEGER NOT NULL CHECK (agreed_line_total_vnd >= 0),
  line_overage_cap_vnd            INTEGER NOT NULL DEFAULT 0 CHECK (line_overage_cap_vnd >= 0),
  preapproved_sub_product_id      TEXT REFERENCES public.products(id) ON DELETE SET NULL,
  preapproved_sub_max_price_vnd   INTEGER,

  -- TRUTH 2: Store Fulfilled Line
  reserved_qty_held               INTEGER NOT NULL DEFAULT 0 CHECK (reserved_qty_held >= 0),
  fulfilled_qty                   INTEGER NOT NULL CHECK (fulfilled_qty >= 0),
  fulfilled_grams                 INTEGER CHECK (fulfilled_grams IS NULL OR fulfilled_grams >= 0),
  fulfilled_line_total_vnd        INTEGER NOT NULL CHECK (fulfilled_line_total_vnd >= 0),
  shortage_qty                    INTEGER NOT NULL DEFAULT 0 CHECK (shortage_qty >= 0),
  shortage_reason                 TEXT,
  shortage_resolution             TEXT NOT NULL DEFAULT 'none'
                                  CHECK (shortage_resolution IN (
                                    'none',
                                    'pending_resolution',
                                    'removed',
                                    'substituted_approved',
                                    'weight_adjusted_auto',
                                    'weight_adjusted_approved',
                                    'found_full'
                                  )),
  substituted_from_item_id        UUID REFERENCES public.order_items(id) ON DELETE SET NULL,

  -- TRUTH 3: Discount Allocation & Refund Ceiling
  allocated_discount_vnd          INTEGER NOT NULL DEFAULT 0 CHECK (allocated_discount_vnd >= 0),
  net_customer_paid_line_vnd      INTEGER NOT NULL CHECK (net_customer_paid_line_vnd >= 0),
  refunded_qty                    INTEGER NOT NULL DEFAULT 0 CHECK (refunded_qty >= 0 AND refunded_qty <= fulfilled_qty),
  refunded_grams                  INTEGER NOT NULL DEFAULT 0 CHECK (refunded_grams >= 0),
  refunded_amount_vnd             INTEGER NOT NULL DEFAULT 0 CHECK (refunded_amount_vnd >= 0 AND refunded_amount_vnd <= net_customer_paid_line_vnd),

  line_status                     TEXT NOT NULL DEFAULT 'pending'
                                  CHECK (line_status IN (
                                    'pending',
                                    'picked_full',
                                    'picked_partial',
                                    'awaiting_customer',
                                    'substituted',
                                    'removed'
                                  )),
  UNIQUE (order_id, line_no)
);

CREATE TABLE public.order_item_picks (
  id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  order_item_id   UUID NOT NULL REFERENCES public.order_items(id) ON DELETE CASCADE,
  batch_id        UUID REFERENCES public.inventory_batches(id) ON DELETE RESTRICT,
  picked_qty      INTEGER NOT NULL CHECK (picked_qty > 0),
  picked_grams    INTEGER CHECK (picked_grams IS NULL OR picked_grams > 0),
  picked_by       UUID REFERENCES public.staff_users(id) ON DELETE SET NULL,
  picked_at       TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE public.picking_shortage_events (
  id                        UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  branch_id                 TEXT NOT NULL REFERENCES public.branches(id) ON DELETE CASCADE,
  order_id                  TEXT NOT NULL REFERENCES public.orders(id) ON DELETE CASCADE,
  order_item_id             UUID NOT NULL REFERENCES public.order_items(id) ON DELETE CASCADE,
  product_id                TEXT NOT NULL REFERENCES public.products(id) ON DELETE CASCADE,
  system_available_at_pick  INTEGER NOT NULL,
  requested_qty             INTEGER NOT NULL,
  found_qty                 INTEGER NOT NULL,
  reason                    TEXT NOT NULL,
  picker_id                 UUID REFERENCES public.staff_users(id) ON DELETE SET NULL,
  stocktake_triggered       BOOLEAN NOT NULL DEFAULT false,
  created_at                TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE public.order_customer_confirmations (
  id                      UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  order_id                TEXT NOT NULL REFERENCES public.orders(id) ON DELETE CASCADE,
  order_item_id           UUID REFERENCES public.order_items(id) ON DELETE CASCADE,
  confirmation_type       TEXT NOT NULL CHECK (confirmation_type IN ('substitution', 'weight_variance', 'reschedule_slot')),
  revision                INTEGER NOT NULL DEFAULT 1,
  proposal_payload        JSONB NOT NULL,
  previous_payable_vnd    INTEGER NOT NULL CHECK (previous_payable_vnd >= 0),
  proposed_payable_vnd    INTEGER NOT NULL CHECK (proposed_payable_vnd >= 0),
  price_delta_vnd         INTEGER GENERATED ALWAYS AS (proposed_payable_vnd - previous_payable_vnd) STORED,
  fallback_action         TEXT NOT NULL,
  status                  TEXT NOT NULL DEFAULT 'pending'
                          CHECK (status IN ('pending', 'accepted', 'rejected', 'remove_item', 'expired_escalated', 'superseded')),
  expires_at              TIMESTAMPTZ NOT NULL,
  customer_response_key   TEXT UNIQUE,
  responded_at            TIMESTAMPTZ,
  created_by              UUID REFERENCES public.staff_users(id) ON DELETE SET NULL,
  created_at              TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE public.order_cancel_requests (
  id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  order_id            TEXT NOT NULL REFERENCES public.orders(id) ON DELETE CASCADE,
  requested_by_type   TEXT NOT NULL CHECK (requested_by_type IN ('customer', 'staff')),
  requested_reason    TEXT NOT NULL,
  stage_at_request    TEXT NOT NULL,
  status              TEXT NOT NULL DEFAULT 'pending_shift_lead'
                      CHECK (status IN ('pending_shift_lead', 'approved_cancelled', 'rejected_continue')),
  line_dispositions   JSONB NOT NULL DEFAULT '[]'::jsonb,
  handled_by          UUID REFERENCES public.staff_users(id) ON DELETE SET NULL,
  resolution_note     TEXT NOT NULL DEFAULT '',
  created_at          TIMESTAMPTZ NOT NULL DEFAULT now(),
  resolved_at         TIMESTAMPTZ
);

CREATE TABLE public.order_amendments (
  id                      UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  order_id                TEXT NOT NULL REFERENCES public.orders(id) ON DELETE CASCADE,
  amendment_type          TEXT NOT NULL CHECK (amendment_type IN ('address_change', 'slot_reschedule', 'fee_adjustment')),
  before_json             JSONB NOT NULL,
  after_json              JSONB NOT NULL,
  fee_delta_vnd           INTEGER NOT NULL DEFAULT 0,
  customer_confirmed      BOOLEAN NOT NULL DEFAULT false,
  confirmed_by_staff_id   UUID REFERENCES public.staff_users(id) ON DELETE SET NULL,
  reason                  TEXT NOT NULL,
  created_at              TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE public.order_status_history (
  id                        BIGINT PRIMARY KEY GENERATED ALWAYS AS IDENTITY,
  order_id                  TEXT NOT NULL REFERENCES public.orders(id) ON DELETE CASCADE,
  from_order_status         TEXT,
  to_order_status           TEXT NOT NULL,
  from_fulfillment_status   TEXT,
  to_fulfillment_status     TEXT,
  actor_type                TEXT NOT NULL CHECK (actor_type IN ('customer', 'staff', 'system', 'webhook')),
  actor_staff_id            UUID REFERENCES public.staff_users(id) ON DELETE SET NULL,
  actor_label               TEXT NOT NULL,
  reason                    TEXT NOT NULL DEFAULT '',
  metadata                  JSONB NOT NULL DEFAULT '{}'::jsonb,
  created_at                TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE public.promotion_redemptions (
  id                    UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  promotion_code        TEXT NOT NULL REFERENCES public.promotions(code) ON DELETE RESTRICT,
  order_id              TEXT NOT NULL UNIQUE REFERENCES public.orders(id) ON DELETE CASCADE,
  buyer_customer_id     UUID REFERENCES public.customers(id) ON DELETE SET NULL,
  discount_amount_vnd   INTEGER NOT NULL CHECK (discount_amount_vnd >= 0),
  status                TEXT NOT NULL DEFAULT 'applied'
                        CHECK (status IN ('applied', 'released')),
  created_at            TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE public.loyalty_ledger (
  id                BIGINT PRIMARY KEY GENERATED ALWAYS AS IDENTITY,
  idempotency_key   TEXT NOT NULL UNIQUE,
  customer_id       UUID NOT NULL REFERENCES public.customers(id) ON DELETE RESTRICT,
  order_id          TEXT REFERENCES public.orders(id) ON DELETE SET NULL,
  entry_type        TEXT NOT NULL CHECK (entry_type IN ('earn', 'redeem', 'refund_restore', 'cancel_clawback', 'manual_adjust')),
  points_delta      INTEGER NOT NULL CHECK (points_delta <> 0),
  balance_after     INTEGER NOT NULL CHECK (balance_after >= 0),
  reason            TEXT NOT NULL,
  actor_staff_id    UUID REFERENCES public.staff_users(id) ON DELETE SET NULL,
  created_at        TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE public.delivery_shipments (
  id                          TEXT PRIMARY KEY,
  order_id                    TEXT NOT NULL REFERENCES public.orders(id) ON DELETE RESTRICT,
  shipment_seq                SMALLINT NOT NULL DEFAULT 1,
  shipment_type               TEXT NOT NULL DEFAULT 'primary'
                              CHECK (shipment_type IN ('primary', 'redelivery', 'replacement_comp')),
  shipper_staff_id            UUID REFERENCES public.staff_users(id) ON DELETE SET NULL,
  external_carrier            TEXT,
  external_tracking_code      TEXT,
  shipper_name                TEXT NOT NULL,
  shipper_phone               TEXT NOT NULL,
  ambient_bags                SMALLINT NOT NULL DEFAULT 1 CHECK (ambient_bags >= 0),
  chilled_bags                SMALLINT NOT NULL DEFAULT 0 CHECK (chilled_bags >= 0),
  frozen_bags                 SMALLINT NOT NULL DEFAULT 0 CHECK (frozen_bags >= 0),
  cod_expected_vnd            INTEGER NOT NULL DEFAULT 0 CHECK (cod_expected_vnd >= 0),
  cod_collected_vnd           INTEGER NOT NULL DEFAULT 0 CHECK (cod_collected_vnd >= 0),
  cold_chain_return_checked   BOOLEAN,
  status                      TEXT NOT NULL DEFAULT 'ready_for_handover'
                              CHECK (status IN ('ready_for_handover', 'out_for_delivery', 'delivered', 'failed', 'returned_to_branch')),
  handed_over_at              TIMESTAMPTZ,
  completed_at                TIMESTAMPTZ,
  created_at                  TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (order_id, shipment_seq)
);

CREATE TABLE public.delivery_attempts (
  id                      UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  shipment_id             TEXT NOT NULL REFERENCES public.delivery_shipments(id) ON DELETE CASCADE,
  attempt_no              SMALLINT NOT NULL CHECK (attempt_no >= 1),
  event_idempotency_key   TEXT NOT NULL UNIQUE,
  outcome                 TEXT NOT NULL CHECK (outcome IN (
                            'delivered',
                            'no_answer',
                            'customer_refused',
                            'wrong_address',
                            'damaged_in_transit',
                            'rescheduled'
                          )),
  proof_image_url         TEXT,
  note                    TEXT NOT NULL DEFAULT '',
  recorded_by             UUID REFERENCES public.staff_users(id) ON DELETE SET NULL,
  occurred_at             TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- ============================================================================
-- MODULE G: PAYMENTS, WEBHOOKS, COD RECONCILIATION & ACCOUNTING PERIODS
-- ============================================================================

CREATE TABLE public.accounting_periods (
  id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  branch_id     TEXT NOT NULL REFERENCES public.branches(id) ON DELETE CASCADE,
  period_start  DATE NOT NULL,
  period_end    DATE NOT NULL,
  status        TEXT NOT NULL DEFAULT 'open' CHECK (status IN ('open', 'locked')),
  locked_by     UUID REFERENCES public.staff_users(id) ON DELETE SET NULL,
  locked_at     TIMESTAMPTZ,
  created_at    TIMESTAMPTZ NOT NULL DEFAULT now(),
  CHECK (period_end >= period_start)
);

CREATE TABLE public.payment_transactions (
  id                UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  order_id          TEXT NOT NULL REFERENCES public.orders(id) ON DELETE RESTRICT,
  branch_id         TEXT NOT NULL REFERENCES public.branches(id) ON DELETE RESTRICT,
  provider          TEXT NOT NULL CHECK (provider IN ('cod', 'sepay_vietqr', 'zalopay', 'momo', 'counter_cash', 'counter_transfer')),
  idempotency_key   TEXT NOT NULL UNIQUE,
  provider_txn_id   TEXT UNIQUE,
  amount_vnd        INTEGER NOT NULL CHECK (amount_vnd > 0),
  currency          TEXT NOT NULL DEFAULT 'VND' CHECK (currency = 'VND'),
  status            TEXT NOT NULL DEFAULT 'initiated'
                    CHECK (status IN ('initiated', 'pending_webhook', 'succeeded', 'failed', 'late_succeeded_needs_review')),
  paid_at           TIMESTAMPTZ,
  raw_metadata      JSONB NOT NULL DEFAULT '{}'::jsonb,
  created_at        TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE public.payment_webhook_events (
  id                      BIGINT PRIMARY KEY GENERATED ALWAYS AS IDENTITY,
  provider                TEXT NOT NULL,
  provider_event_id       TEXT NOT NULL,
  payment_transaction_id  UUID REFERENCES public.payment_transactions(id) ON DELETE SET NULL,
  signature_valid         BOOLEAN NOT NULL,
  payload                 JSONB NOT NULL,
  processing_status       TEXT NOT NULL CHECK (processing_status IN (
                            'processed',
                            'ignored_duplicate',
                            'unmatched_amount_or_order',
                            'failed'
                          )),
  received_at             TIMESTAMPTZ NOT NULL DEFAULT now(),
  processed_at            TIMESTAMPTZ,
  UNIQUE (provider, provider_event_id)
);

CREATE TABLE public.cod_reconciliations (
  id                      TEXT PRIMARY KEY,
  branch_id               TEXT NOT NULL REFERENCES public.branches(id) ON DELETE RESTRICT,
  shipper_staff_id        UUID REFERENCES public.staff_users(id) ON DELETE SET NULL,
  shipper_name            TEXT NOT NULL,
  expected_total_vnd      BIGINT NOT NULL CHECK (expected_total_vnd >= 0),
  handed_over_total_vnd   BIGINT NOT NULL CHECK (handed_over_total_vnd >= 0),
  variance_vnd            BIGINT GENERATED ALWAYS AS (handed_over_total_vnd - expected_total_vnd) STORED,
  status                  TEXT NOT NULL DEFAULT 'open'
                          CHECK (status IN ('open', 'variance_open', 'closed')),
  variance_assignee_id    UUID REFERENCES public.staff_users(id) ON DELETE SET NULL,
  note                    TEXT NOT NULL DEFAULT '',
  reconciled_by           UUID NOT NULL REFERENCES public.staff_users(id) ON DELETE RESTRICT,
  created_at              TIMESTAMPTZ NOT NULL DEFAULT now(),
  closed_at               TIMESTAMPTZ
);

CREATE TABLE public.cod_reconciliation_items (
  reconciliation_id       TEXT NOT NULL REFERENCES public.cod_reconciliations(id) ON DELETE CASCADE,
  shipment_id             TEXT NOT NULL UNIQUE REFERENCES public.delivery_shipments(id) ON DELETE RESTRICT,
  order_id                TEXT NOT NULL REFERENCES public.orders(id) ON DELETE RESTRICT,
  expected_vnd            INTEGER NOT NULL CHECK (expected_vnd >= 0),
  actual_handed_over_vnd  INTEGER NOT NULL CHECK (actual_handed_over_vnd >= 0),
  PRIMARY KEY (reconciliation_id, shipment_id)
);

-- ============================================================================
-- MODULE H: AFTER-SALES RETURNS, DUAL APPROVAL, REFUNDS, TICKETS & OUTBOX
-- ============================================================================

CREATE TABLE public.order_returns (
  id                        TEXT PRIMARY KEY,
  idempotency_key           TEXT UNIQUE,
  order_id                  TEXT NOT NULL REFERENCES public.orders(id) ON DELETE RESTRICT,
  shipment_id               TEXT REFERENCES public.delivery_shipments(id) ON DELETE SET NULL,
  return_type               TEXT NOT NULL CHECK (return_type IN ('refund_only', 'return_and_refund', 'redelivery_replacement')),
  reason_category           TEXT NOT NULL CHECK (reason_category IN (
                              'missing_item',
                              'damaged_spoiled',
                              'wrong_item',
                              'weight_shortage',
                              'late_delivery',
                              'cancelled_paid_order',
                              'changed_mind'
                            )),
  policy_version_id         UUID REFERENCES public.policy_versions(id) ON DELETE SET NULL,
  requires_second_approval  BOOLEAN NOT NULL DEFAULT false,
  status                    TEXT NOT NULL DEFAULT 'pending'
                            CHECK (status IN (
                              'pending',
                              'awaiting_second_approver',
                              'approved',
                              'rejected',
                              'completed'
                            )),
  approved_refund_vnd       INTEGER NOT NULL DEFAULT 0 CHECK (approved_refund_vnd >= 0),
  approved_points_restore   INTEGER NOT NULL DEFAULT 0 CHECK (approved_points_restore >= 0),
  customer_note             TEXT NOT NULL DEFAULT '',
  evidence_urls             TEXT[] NOT NULL DEFAULT '{}',
  requested_by_type         TEXT NOT NULL CHECK (requested_by_type IN ('customer', 'staff', 'system')),
  first_approver_id         UUID REFERENCES public.staff_users(id) ON DELETE SET NULL,
  second_approver_id        UUID REFERENCES public.staff_users(id) ON DELETE SET NULL,
  rejection_reason          TEXT,
  created_at                TIMESTAMPTZ NOT NULL DEFAULT now(),
  approved_at               TIMESTAMPTZ,
  completed_at              TIMESTAMPTZ,
  CONSTRAINT chk_distinct_dual_approvers
    CHECK (second_approver_id IS NULL OR second_approver_id <> first_approver_id)
);

CREATE TABLE public.order_return_items (
  id                    UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  return_id             TEXT NOT NULL REFERENCES public.order_returns(id) ON DELETE CASCADE,
  order_item_id         UUID NOT NULL REFERENCES public.order_items(id) ON DELETE RESTRICT,
  claimed_qty           INTEGER NOT NULL CHECK (claimed_qty > 0),
  approved_qty          INTEGER NOT NULL DEFAULT 0 CHECK (approved_qty >= 0 AND approved_qty <= claimed_qty),
  approved_amount_vnd   INTEGER NOT NULL DEFAULT 0 CHECK (approved_amount_vnd >= 0),
  disposition           TEXT CHECK (disposition IS NULL OR disposition IN ('not_returned', 'restock_sellable', 'quarantine', 'dispose'))
);

CREATE TABLE public.refund_payouts (
  id                    UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  return_id             TEXT REFERENCES public.order_returns(id) ON DELETE RESTRICT,
  order_id              TEXT NOT NULL REFERENCES public.orders(id) ON DELETE RESTRICT,
  branch_id             TEXT NOT NULL REFERENCES public.branches(id) ON DELETE RESTRICT,
  idempotency_key       TEXT NOT NULL UNIQUE,
  payout_method         TEXT NOT NULL CHECK (payout_method IN ('bank_transfer', 'gateway_reversal', 'cash', 'store_credit')),
  amount_vnd            INTEGER NOT NULL CHECK (amount_vnd > 0),
  provider_or_bank_ref  TEXT NOT NULL,
  status                TEXT NOT NULL DEFAULT 'pending'
                        CHECK (status IN ('pending', 'succeeded', 'failed')),
  executed_by           UUID REFERENCES public.staff_users(id) ON DELETE SET NULL,
  executed_at           TIMESTAMPTZ,
  created_at            TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE public.support_tickets (
  id                  TEXT PRIMARY KEY,
  idempotency_key     TEXT UNIQUE,
  order_id            TEXT REFERENCES public.orders(id) ON DELETE SET NULL,
  order_item_id       UUID REFERENCES public.order_items(id) ON DELETE SET NULL,
  buyer_customer_id   UUID REFERENCES public.customers(id) ON DELETE SET NULL,
  branch_id           TEXT REFERENCES public.branches(id) ON DELETE SET NULL,
  category            TEXT NOT NULL CHECK (category IN ('missing_item', 'wrong_item', 'damaged', 'late_delivery', 'billing_mismatch', 'other')),
  priority            TEXT NOT NULL DEFAULT 'normal' CHECK (priority IN ('low', 'normal', 'high', 'urgent')),
  status              TEXT NOT NULL DEFAULT 'open' CHECK (status IN ('open', 'in_progress', 'resolved', 'closed')),
  subject             TEXT NOT NULL,
  assignee_id         UUID REFERENCES public.staff_users(id) ON DELETE SET NULL,
  resolution_summary  TEXT NOT NULL DEFAULT '',
  created_at          TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at          TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE public.support_ticket_messages (
  id                UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  ticket_id         TEXT NOT NULL REFERENCES public.support_tickets(id) ON DELETE CASCADE,
  sender_type       TEXT NOT NULL CHECK (sender_type IN ('customer', 'staff', 'system')),
  sender_staff_id   UUID REFERENCES public.staff_users(id) ON DELETE SET NULL,
  body              TEXT NOT NULL,
  attachment_urls   TEXT[] NOT NULL DEFAULT '{}',
  is_internal_note  BOOLEAN NOT NULL DEFAULT false,
  created_at        TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE public.product_reviews (
  id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  product_id      TEXT NOT NULL REFERENCES public.products(id) ON DELETE CASCADE,
  order_id        TEXT NOT NULL REFERENCES public.orders(id) ON DELETE CASCADE,
  customer_id     UUID REFERENCES public.customers(id) ON DELETE SET NULL,
  display_name    TEXT NOT NULL,
  rating          SMALLINT NOT NULL CHECK (rating BETWEEN 1 AND 5),
  comment         TEXT NOT NULL,
  status          TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'approved', 'hidden')),
  staff_reply     TEXT NOT NULL DEFAULT '',
  replied_by      UUID REFERENCES public.staff_users(id) ON DELETE SET NULL,
  replied_at      TIMESTAMPTZ,
  created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (order_id, product_id)
);

CREATE TABLE public.approvals (
  id                  TEXT PRIMARY KEY,
  branch_id           TEXT REFERENCES public.branches(id) ON DELETE CASCADE,
  action_type         TEXT NOT NULL,
  reference_type      TEXT NOT NULL,
  reference_id        TEXT NOT NULL,
  impact_amount_vnd   BIGINT NOT NULL DEFAULT 0,
  payload             JSONB NOT NULL DEFAULT '{}'::jsonb,
  status              TEXT NOT NULL DEFAULT 'pending'
                      CHECK (status IN ('pending', 'approved', 'rejected')),
  requested_by        UUID REFERENCES public.staff_users(id) ON DELETE SET NULL,
  reviewed_by         UUID REFERENCES public.staff_users(id) ON DELETE SET NULL,
  review_note         TEXT NOT NULL DEFAULT '',
  created_at          TIMESTAMPTZ NOT NULL DEFAULT now(),
  reviewed_at         TIMESTAMPTZ
);

CREATE TABLE public.outbox_events (
  id              BIGINT PRIMARY KEY GENERATED ALWAYS AS IDENTITY,
  branch_id       TEXT REFERENCES public.branches(id) ON DELETE SET NULL,
  event_type      TEXT NOT NULL,
  aggregate_type  TEXT NOT NULL,
  aggregate_id    TEXT NOT NULL,
  payload         JSONB NOT NULL,
  status          TEXT NOT NULL DEFAULT 'pending'
                  CHECK (status IN ('pending', 'processing', 'published', 'dead_letter')),
  attempt_count   SMALLINT NOT NULL DEFAULT 0,
  next_retry_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
  last_error      TEXT,
  created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
  published_at    TIMESTAMPTZ
);

CREATE TABLE public.zalo_notification_logs (
  id                BIGINT PRIMARY KEY GENERATED ALWAYS AS IDENTITY,
  outbox_event_id   BIGINT UNIQUE REFERENCES public.outbox_events(id) ON DELETE SET NULL,
  order_id          TEXT REFERENCES public.orders(id) ON DELETE SET NULL,
  recipient_phone   TEXT,
  zalo_user_id      TEXT,
  template_key      TEXT NOT NULL,
  is_dry_run        BOOLEAN NOT NULL DEFAULT false,
  provider_msg_id   TEXT,
  status            TEXT NOT NULL CHECK (status IN ('queued', 'sent', 'failed')),
  error_detail      TEXT,
  sent_at           TIMESTAMPTZ,
  created_at        TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- ============================================================================
-- INDEXING STRATEGY (ADMIN DRILL-DOWNS, VIETNAMESE SEARCH, FEFO, OUTBOX)
-- ============================================================================

CREATE INDEX idx_orders_branch_status_created
  ON public.orders (branch_id, order_status, created_at DESC);

CREATE INDEX idx_orders_branch_fulfillment_due
  ON public.orders (branch_id, fulfillment_status, pack_due_at ASC)
  WHERE order_status NOT IN ('completed', 'cancelled');

CREATE INDEX idx_orders_pending_confirm_due
  ON public.orders (branch_id, confirm_due_at ASC)
  WHERE order_status = 'pending';

CREATE INDEX idx_orders_unreconciled_cod
  ON public.orders (branch_id, cod_reconciliation_status)
  WHERE cod_reconciliation_status IN ('collected_unreconciled', 'variance_open');

CREATE INDEX idx_orders_buyer_customer
  ON public.orders (buyer_customer_id, created_at DESC)
  WHERE buyer_customer_id IS NOT NULL;

CREATE INDEX idx_orders_buyer_session
  ON public.orders (buyer_session_id, created_at DESC)
  WHERE buyer_session_id IS NOT NULL;

CREATE INDEX idx_order_items_order
  ON public.order_items (order_id, line_no);

CREATE INDEX idx_products_category_active
  ON public.products (category_id, active);

CREATE INDEX idx_products_search_trgm
  ON public.products USING GIN (name_unaccent gin_trgm_ops);

CREATE INDEX idx_products_tags_gin
  ON public.products USING GIN (tags);

CREATE INDEX idx_branch_products_attention
  ON public.branch_products (branch_id, available_qty, reorder_point)
  WHERE is_selling = true;

CREATE INDEX idx_batches_fefo_pick
  ON public.inventory_batches (branch_id, product_id, expires_at ASC)
  WHERE status = 'sellable' AND remaining_qty > 0;

CREATE INDEX idx_stock_movements_product_time
  ON public.stock_movements (branch_id, product_id, created_at DESC);

CREATE INDEX idx_shortage_events_branch_product
  ON public.picking_shortage_events (branch_id, product_id, created_at DESC);

CREATE INDEX idx_confirmations_pending_expiry
  ON public.order_customer_confirmations (status, expires_at ASC)
  WHERE status = 'pending';

CREATE INDEX idx_payment_txns_branch_paid
  ON public.payment_transactions (branch_id, status, paid_at DESC);

CREATE INDEX idx_outbox_pending
  ON public.outbox_events (next_retry_at ASC)
  WHERE status IN ('pending', 'processing');

CREATE INDEX idx_audit_logs_branch_time
  ON public.audit_logs (branch_id, created_at DESC);

-- ============================================================================
-- SECURITY: ENABLE ROW LEVEL SECURITY ON EVERY PUBLIC TABLE
-- (Blocks all direct PostgREST anon access; Backend API uses server DB role)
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
    EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY;', tbl.tablename);
  END LOOP;
END $$;

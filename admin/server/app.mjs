import {publicProduct,publicCms} from './catalog-profile.mjs';
import express from 'express';
import { staffRouter } from './staff.mjs';
import { storefrontRouter } from './storefront.mjs';
import { scheduledDeliveryEnabled } from './delivery.mjs';
import cors from 'cors';
import helmet from 'helmet';
import { DomainError } from './stock-ledger.mjs';

export function createApp(pool) {
  const app = express();
  app.use(helmet());
  app.use(cors());
  app.use(express.json({ limit: '1mb' }));

  app.use('/api/v1/admin',staffRouter(pool));
  app.use('/api/v1', storefrontRouter(pool));

  app.get('/api/v1/system/health', async (_req, res, next) => {
    try {
      const [dbRes, outboxRes] = await Promise.all([
        pool.query(`
          SELECT
            COUNT(*)::int AS total_tables,
            COUNT(*) FILTER (WHERE rowsecurity = true)::int AS rls_tables
          FROM pg_tables
          WHERE schemaname = 'public'
        `),
        pool.query(`
          SELECT COUNT(*)::int AS pending_events
          FROM public.outbox_events
          WHERE status IN ('pending', 'processing')
        `),
      ]);
      res.json({
        ok: true,
        contractVersion: 1,
        database: dbRes.rows[0],
        outboxPending: outboxRes.rows[0].pending_events,
        serverTime: new Date().toISOString(),
      });
    } catch (err) {
      next(err);
    }
  });

  app.get('/api/v1/catalog', async (req, res, next) => {
    res.set('Cache-Control', 'no-store');
    try {
      const branchResult = req.query.branch_id
        ? await pool.query('SELECT * FROM public.branches WHERE id = $1 AND active = true', [req.query.branch_id])
        : await pool.query('SELECT * FROM public.branches WHERE is_default = true AND active = true LIMIT 1');

      if (branchResult.rowCount === 0) {
        throw new DomainError('BRANCH_NOT_FOUND', 'Không tìm thấy chi nhánh phục vụ.', 404);
      }
      const branch = branchResult.rows[0];

      const [configRes, categoriesRes, productsRes, promosRes, zonesRes, slotsRes, cmsRes] = await Promise.all([
        pool.query('SELECT * FROM public.branch_operational_configs WHERE branch_id = $1', [branch.id]),
        pool.query('SELECT * FROM public.categories WHERE active = true ORDER BY sort_order ASC'),
        pool.query(
          `SELECT
             p.id, p.product_group_id, p.sku_code, p.barcode, p.category_id, p.name, p.brand, p.origin,
             p.variant_label,p.variant_attributes,p.target_market,p.import_channel,p.gallery_urls,p.price_version,
             p.unit_label, p.sale_mode, p.price_per_kg_vnd, p.estimated_weight_grams,
             p.storage_mode, p.substitution_policy, p.image_url, p.description, p.tags, p.rating_avg, p.rating_count,
             COALESCE(bp.promo_price_vnd, bp.regular_price_vnd, p.base_price_vnd) AS price_vnd,
             p.compare_at_price_vnd,
             bp.online_available_qty AS stock
           FROM public.products p
           JOIN public.branch_products bp ON bp.product_id = p.id AND bp.branch_id = $1
           WHERE p.active = true AND bp.is_selling = true
           ORDER BY p.category_id, p.name ASC`,
          [branch.id]
        ),
        pool.query(
          `SELECT
             code, title, promo_type AS type, percent_off AS percent,
             fixed_amount_vnd AS "fixedAmount", min_subtotal_vnd AS minimum, max_discount_vnd AS maximum
           FROM public.promotions
           WHERE active = true
             AND (starts_at IS NULL OR starts_at <= now())
             AND (expires_at IS NULL OR expires_at > now())
             AND (applicable_branch_ids IS NULL OR $1 = ANY(applicable_branch_ids))
           ORDER BY code ASC`,
          [branch.id]
        ),
        pool.query('SELECT * FROM public.delivery_zones WHERE branch_id = $1 AND active = true ORDER BY sort_order ASC', [branch.id]),
        pool.query('SELECT * FROM public.delivery_slot_templates WHERE branch_id = $1 AND active = true ORDER BY sort_order ASC', [branch.id]),
        pool.query(
          `SELECT id, content_json, published_at
           FROM public.cms_revisions
           WHERE status = 'published' AND (branch_id = $1 OR branch_id IS NULL)
           ORDER BY (branch_id IS NOT NULL) DESC, published_at DESC, id DESC
           LIMIT 1`,
          [branch.id]
        ),
      ]);

      res.json({
        contractVersion: 1,
        orderRequestContractVersion: 1,
        catalogSchemaVersion: 2,
        identity: { accountLinkingEnabled: false },
        branch: {
          id: branch.id,
          name: branch.name,
          address: branch.address,
          acceptingNewOrders: branch.accepting_new_orders,
          pauseReason: branch.pause_reason || '',
          supportPhone: branch.support_phone,
        },
        thresholds: configRes.rows[0] || null,
        categories: categoriesRes.rows,
        products: productsRes.rows.map(publicProduct),
        promotions: promosRes.rows,
        deliveryZones: zonesRes.rows,
        ...(scheduledDeliveryEnabled() && { delivery: { contractVersion: 1 } }),
        slotTemplates: slotsRes.rows,
        cms: cmsRes.rows[0] ? {...cmsRes.rows[0],content_json:publicCms(cmsRes.rows[0].content_json,productsRes.rows.filter(p=>publicProduct(p).purchaseEligibility.allowed),categoriesRes.rows)} : null,
      });
    } catch (err) {
      next(err);
    }
  });

  app.get('/api/v1/products/suggest', async (req, res, next) => {
    try {
      const q = String(req.query.q || '').trim();
      const branchId = String(req.query.branch_id || 'konni-main');
      if (!q) {
        return res.json({ items: [] });
      }
      const { rows } = await pool.query(
        `SELECT
           p.id,p.product_group_id,p.sku_code,p.barcode,p.category_id,p.name,p.brand,p.origin,p.image_url,p.unit_label,p.sale_mode,
           p.variant_label,p.variant_attributes,p.target_market,p.import_channel,p.gallery_urls,p.price_version,p.substitution_policy,
           p.price_per_kg_vnd, p.estimated_weight_grams,
           COALESCE(bp.promo_price_vnd, bp.regular_price_vnd, p.base_price_vnd) AS price_vnd,
           bp.online_available_qty AS stock
         FROM public.products p
         JOIN public.branch_products bp ON bp.product_id = p.id AND bp.branch_id = $1
         WHERE p.active = true AND bp.is_selling = true
           AND (
             p.name_unaccent ILIKE '%' || public.konni_normalize_vi($2) || '%'
             OR EXISTS (
               SELECT 1 FROM unnest(p.search_synonyms) syn
               WHERE public.konni_normalize_vi(syn) ILIKE '%' || public.konni_normalize_vi($2) || '%'
             )
           )
         ORDER BY (bp.online_available_qty > 0) DESC, p.name ASC
         LIMIT 5`,
        [branchId, q]
      );
      res.json({ items: rows.map(publicProduct) });
    } catch (err) {
      next(err);
    }
  });

  app.use((err, _req, res, _next) => {
    if (err instanceof DomainError) {
      return res.status(err.status).json({
        error: { code: err.code, message: err.message, details: err.details },
      });
    }
    console.error('[api-error]', err.name);
    res.status(500).json({
      error: { code: 'INTERNAL_ERROR', message: 'Lỗi máy chủ nội bộ.' },
    });
  });

  return app;
}

import {addressMatchesZone,normalizeZoneText} from './zone-validation.mjs';
import {purchaseEligibility,productUnit} from './catalog-profile.mjs';
import { randomBytes, createHash } from 'node:crypto';
import { Router } from 'express';
import { withTransaction } from './db.mjs';
import { shippingQuote } from './shipping-quote.mjs';
import { mountDelivery, releaseDeliverySlot, reserveDeliverySlot, scheduledDeliveryEnabled, validateDelivery } from './delivery.mjs';
import {
  DomainError,
  reserveOnlineStock,
  releaseOrQuarantineOrderStock,
} from './stock-ledger.mjs';

const sha256 = (value) => createHash('sha256').update(String(value)).digest('hex');
const wrap = (fn) => (req, res, next) => Promise.resolve(fn(req, res, next)).catch(next);

function normalizeVnPhone(raw) {
  const digits = String(raw || '').replace(/[\s().-]/g, '');
  if (/^\+84[35789]\d{8}$/.test(digits)) return '0' + digits.slice(3);
  return digits;
}

function formatVnDateStamp(now = new Date()) {
  const parts = new Intl.DateTimeFormat('en-CA', {
    timeZone: 'Asia/Ho_Chi_Minh',
    year: '2-digit',
    month: '2-digit',
    day: '2-digit',
  }).formatToParts(now);
  const get = (t) => parts.find((p) => p.type === t)?.value || '00';
  return `${get('year')}${get('month')}${get('day')}`;
}

async function resolveDefaultBranch(db, requestedBranchId) {
  const { rows } = requestedBranchId
    ? await db.query('SELECT * FROM public.branches WHERE id = $1 AND active = true', [requestedBranchId])
    : await db.query('SELECT * FROM public.branches WHERE is_default = true AND active = true LIMIT 1');
  if (!rows[0]) throw new DomainError('BRANCH_NOT_FOUND', 'Không tìm thấy chi nhánh phục vụ.', 404);
  return rows[0];
}

async function resolveBuyerSession(db, req, autoCreate = false) {
  const match = /^Bearer\s+([A-Za-z0-9_-]{16,128})$/.exec(req.get('Authorization') || '');
  if (match) {
    const hash = sha256(match[1]);
    const { rows } = await db.query(
      `UPDATE public.customer_sessions
       SET last_seen_at = now()
       WHERE token_hash = $1 AND expires_at > now()
       RETURNING id, customer_id, channel`,
      [hash]
    );
    // Legacy account bindings were not server-verified. Restrict access to
    // the original buyer session until a trusted identity verifier is installed.
    if (rows[0]) return { ...rows[0], customer_id: null, rawToken: match[1] };
    throw new DomainError('SESSION_EXPIRED', 'Phiên mua sắm đã hết hạn.', 401);
  }
  if (!autoCreate) {
    throw new DomainError('SESSION_REQUIRED', 'Vui lòng khởi tạo phiên mua sắm.', 401);
  }
  const rawToken = randomBytes(24).toString('hex');
  const { rows } = await db.query(
    `INSERT INTO public.customer_sessions (token_hash, channel, expires_at)
     VALUES ($1, 'zalo_mini_app', now() + interval '30 days')
     RETURNING id, customer_id, channel`,
    [sha256(rawToken)]
  );
  return { ...rows[0], rawToken };
}

async function computeQuoteData(db, { branchId, items, promoCode, fulfillmentMethod = 'delivery', deliveryArea = '', delivery = null, lockStock = false, deliveryAddress, bindAddress=deliveryAddress!==undefined }) {
  if (!Array.isArray(items) || items.length === 0 || items.length > 50) {
    throw new DomainError('EMPTY_CART', 'Giỏ hàng trống hoặc vượt số dòng cho phép.', 400);
  }

  const normalizedItems = [];
  const merged = new Map();
  for (const raw of items) {
    const productId = String(raw?.productId || '').trim();
    const qty = Number(raw?.qty ?? raw?.quantity ?? 0);
    if (!productId || !Number.isInteger(qty) || qty < 1 || qty > 99) {
      throw new DomainError('INVALID_CART_ITEM', 'Kiểm tra lại số lượng sản phẩm trong giỏ.', 400);
    }
    const prev = merged.get(productId);
    if((prev?.quantity??0)+qty>99)throw new DomainError('INVALID_CART_ITEM','Mỗi SKU tối đa 99 sản phẩm.',400);
    merged.set(productId, {
      productId,
      quantity: (prev?.quantity || 0) + qty,
      isMustHave: Boolean(prev?.isMustHave || raw?.isMustHave),
      preapprovedSubProductId: raw?.preapprovedSubProductId ? String(raw.preapprovedSubProductId) : prev?.preapprovedSubProductId,
      preapprovedSubMaxPriceVnd:
        raw?.preapprovedSubMaxPriceVnd != null ? Number(raw.preapprovedSubMaxPriceVnd) : prev?.preapprovedSubMaxPriceVnd,
    });
  }
  for (const v of merged.values()) normalizedItems.push(v);

  const productIds = normalizedItems.map((i) => i.productId);
  // Freeze SKU metadata before branch-stock locks; Admin edits lock product first too.
  if(lockStock)await db.query('SELECT id FROM public.products WHERE id=ANY($1::text[]) ORDER BY id FOR SHARE',[productIds]);
  const { rows: productRows } = await db.query(
    `SELECT
       p.id, p.sku_code, p.name, p.unit_label, p.image_url, p.category_id,p.product_group_id,p.variant_label,p.variant_attributes,p.price_version,p.brand,p.origin,p.target_market,p.import_channel,
       p.sale_mode, p.price_per_kg_vnd, p.estimated_weight_grams,
       p.storage_mode, p.substitution_policy, p.active,
       COALESCE(bp.promo_price_vnd, bp.regular_price_vnd, p.base_price_vnd) AS unit_price_vnd,
       bp.online_available_qty, bp.is_selling
     FROM public.products p
     JOIN public.branch_products bp ON bp.product_id = p.id AND bp.branch_id = $1
     WHERE p.id = ANY($2::text[])
     ${lockStock ? 'ORDER BY bp.product_id FOR UPDATE OF bp' : ''}`,
    [branchId, productIds]
  );

  const prodMap = new Map(productRows.map((r) => [r.id, r]));
  const quoteLines = [];
  for (const item of normalizedItems) {
    const p = prodMap.get(item.productId);
    if (!p || !p.active || !p.is_selling) {
      throw new DomainError('PRODUCT_UNAVAILABLE', `Sản phẩm ${p?.name || item.productId} hiện ngừng bán.`, 409);
    }
    const eligibility=purchaseEligibility(p);
    if(!eligibility.allowed)throw new DomainError('PRODUCT_PROFILE_INCOMPLETE','Thông tin quy cách sản phẩm chưa đầy đủ. Vui lòng chọn sản phẩm khác hoặc liên hệ cửa hàng.',409,{productId:p.id,reasons:eligibility.reasons});
    if (item.quantity > p.online_available_qty) {
      throw new DomainError(
        'INSUFFICIENT_STOCK',
        `${p.name} chỉ còn ${p.online_available_qty} phần.`,
        409
      );
    }
    const lineTotal = p.unit_price_vnd * item.quantity;
    quoteLines.push({
      productId: p.id,
      skuCode: p.sku_code,
      name: p.name,
      image: p.image_url,
      unit: productUnit(p),
      profile:{productGroupId:p.product_group_id??null,variantLabel:p.variant_label??'',variantAttributes:p.variant_attributes??{},metadataVersion:String(p.price_version??1),brand:p.brand??'',origin:p.origin??'',targetMarket:p.target_market??'',importChannel:p.import_channel??''},
      quantity: item.quantity,
      price: p.unit_price_vnd,
      total: lineTotal,
      saleMode: p.sale_mode,
      storageMode: p.storage_mode,
      pricePerKgVnd: p.price_per_kg_vnd,
      estimatedGrams: p.estimated_weight_grams ? p.estimated_weight_grams * item.quantity : null,
      isMustHave: item.isMustHave,
      preapprovedSubProductId: item.preapprovedSubProductId || null,
      preapprovedSubMaxPriceVnd: item.preapprovedSubMaxPriceVnd ?? null,
      substitutionPolicy: p.substitution_policy,
    });
  }

  const subtotal = quoteLines.reduce((sum, l) => sum + l.total, 0);
  const code = String(promoCode || '').trim().toUpperCase();
  let discount = 0;
  let promoQualified = false;
  let freeshipFromPromo = false;

  if (code) {
    const { rows: promoRows } = await db.query(
      `SELECT * FROM public.promotions
       WHERE code = $1 AND active = true
         AND (starts_at IS NULL OR starts_at <= now())
         AND (expires_at IS NULL OR expires_at > now())
         AND (applicable_branch_ids IS NULL OR $2 = ANY(applicable_branch_ids))
         ${lockStock?'FOR UPDATE':''}`,
      [code, branchId]
    );
    const promo = promoRows[0];
    if (!promo) {
      throw new DomainError('INVALID_PROMO', 'Mã ưu đãi không tồn tại hoặc đã hết hạn.', 400);
    }
    if (subtotal < promo.min_subtotal_vnd) {
      throw new DomainError(
        'PROMO_MIN_NOT_MET',
        `Đơn cần tối thiểu ${promo.min_subtotal_vnd.toLocaleString('vi-VN')}đ để dùng mã ${code}.`,
        400
      );
    }
    if (promo.max_total_uses !== null && promo.used_count >= promo.max_total_uses) {
      throw new DomainError('PROMO_EXHAUSTED', `Mã ${code} đã hết lượt sử dụng.`, 400);
    }
    if (promo.promo_type === 'percent') {
      discount = Math.floor((subtotal * promo.percent_off) / 100);
      if (promo.max_discount_vnd > 0) discount = Math.min(discount, promo.max_discount_vnd);
    } else if (promo.promo_type === 'fixed') {
      discount = Math.min(promo.fixed_amount_vnd, subtotal);
    } else if (promo.promo_type === 'freeship') {
      freeshipFromPromo = true;
    }
    promoQualified = true;
  }

  // Delivery always uses an explicitly selected active zone of this branch.
  const { rows: zones } = await db.query(
    delivery?'SELECT * FROM public.delivery_zones WHERE branch_id = $1 AND active = true AND id = $2':
      'SELECT * FROM public.delivery_zones WHERE branch_id = $1 AND active = true AND name = $2',
    [branchId, delivery?.areaId??deliveryArea]
  );
  if(zones.length>1)throw new DomainError('DELIVERY_ZONE_AMBIGUOUS','Tên vùng giao không duy nhất. Chọn lại vùng hoặc liên hệ cửa hàng.',409);
  const zone=zones[0];
  if(fulfillmentMethod==='delivery'&&!delivery&&deliveryAddress!==undefined){
    if(typeof deliveryAddress!=='string'||deliveryAddress.trim().length<10||deliveryAddress.trim().length>300)throw new DomainError('INVALID_RECIPIENT','Bổ sung địa chỉ đầy đủ để kiểm tra vùng giao.',400);
    if(zone&&!addressMatchesZone(deliveryAddress,zone))throw new DomainError('ADDRESS_OUT_OF_ZONE','Địa chỉ chưa khớp phường/xã của vùng giao đã chọn.',409);
  }
  const { zoneId, freeshipQualified, shipping } = shippingQuote(zone, {
    subtotal, fulfillmentMethod, freeShipping: freeshipFromPromo,
    surcharge: delivery?.surchargeVnd ?? 0,
  });
  const total = Math.max(subtotal - discount + shipping, 0);

  const fingerprint = sha256(
    JSON.stringify({
      branchId,
      fulfillmentMethod,
      zoneId,
      ...(bindAddress&&!delivery&&{address:normalizeZoneText(deliveryAddress)}),
      delivery: delivery == null ? null : [delivery.slotId, delivery.verificationId, delivery.startsAt, delivery.endsAt],
      lines: quoteLines.map((l) => [l.productId, l.quantity, l.price, l.isMustHave, l.unit, l.profile.metadataVersion]),
      code,
      subtotal,
      discount,
      shipping,
      total,
    })
  ).slice(0, 32);

  return {
    zoneId,
    items: quoteLines,
    subtotal,
    discount,
    shipping,
    total,
    coupon: code,
    fulfillmentMethod,
    freeshipQualified,
    promoQualified,
    fingerprint,
  };
}

export async function loadFormattedOrder(db, orderId) {
  const { rows: orderRows } = await db.query('SELECT * FROM public.orders WHERE id = $1', [orderId]);
  const o = orderRows[0];
  if (!o) throw new DomainError('ORDER_NOT_FOUND', 'Không tìm thấy đơn hàng.', 404);

  const [linesRes, confRes, retRes, tktRes, histRes, zoneRes] = await Promise.all([
    db.query('SELECT * FROM public.order_items WHERE order_id = $1 ORDER BY line_no ASC', [orderId]),
    db.query('SELECT * FROM public.order_customer_confirmations WHERE order_id = $1 ORDER BY created_at DESC', [orderId]),
    db.query(
      `SELECT r.*,
              (SELECT p.provider_or_bank_ref FROM public.refund_payouts p WHERE p.return_id = r.id AND p.status = 'succeeded' LIMIT 1) AS payout_ref
       FROM public.order_returns r
       WHERE r.order_id = $1
       ORDER BY r.created_at DESC`,
      [orderId]
    ),
    db.query('SELECT * FROM public.support_tickets WHERE order_id = $1 ORDER BY created_at DESC', [orderId]),
    db.query('SELECT * FROM public.order_status_history WHERE order_id = $1 ORDER BY created_at ASC', [orderId]),
    o.delivery_zone_id
      ? db.query('SELECT name FROM public.delivery_zones WHERE id = $1', [o.delivery_zone_id])
      : Promise.resolve({ rows: [] }),
  ]);

  return {
    id: o.id,
    version: o.version,
    branchId: o.branch_id,
    sourceChannel: o.source_channel,
    fulfillmentMethod: o.fulfillment_method,
    promoCode: o.promo_code || '',
    deliveryArea: zoneRes.rows[0]?.name || o.current_recipient_snapshot?.deliveryArea || undefined,
    delivery: o.current_recipient_snapshot?.delivery || undefined,
    statuses: {
      order: o.order_status,
      fulfillment: o.fulfillment_status,
      payment: o.payment_status,
      codReconciliation: o.cod_reconciliation_status,
      aftersales: o.aftersales_status,
    },
    ownership: {
      buyerCustomerId: o.buyer_customer_id,
      isAuthenticatedAccount: Boolean(o.buyer_customer_id),
    },
    recipient: {
      name: o.recipient_name,
      phone: o.recipient_phone,
      address: o.delivery_address,
      note: o.delivery_note,
    },
    customerAgreements: {
      fulfillmentMethod: o.fulfillment_method,
      defaultOosAction: o.default_oos_action,
      allowUnderweightPct: Number(o.allow_underweight_pct),
      allowOverweightPct: Number(o.allow_overweight_pct),
      orderOverageCapVnd: o.order_overage_cap_vnd,
      freeshipLocked: o.freeship_qualified_at_commit,
      promoLocked: o.promo_qualified_at_commit,
    },
    amounts: {
      agreed: {
        subtotalVnd: o.agreed_subtotal_vnd,
        discountVnd: o.agreed_discount_vnd + o.agreed_points_discount_vnd,
        shippingVnd: o.agreed_shipping_vnd,
        payableVnd: o.agreed_payable_vnd,
      },
      fulfilled: {
        subtotalVnd: o.fulfilled_subtotal_vnd,
        discountVnd: o.final_discount_vnd + o.final_points_discount_vnd,
        shippingVnd: o.final_shipping_vnd,
        payableVnd: o.final_payable_vnd,
      },
      settlement: {
        paidVnd: o.paid_total_vnd,
        refundedVnd: o.refunded_total_vnd,
        collectMoreDueVnd: o.collect_more_due_vnd,
        refundDueVnd: o.refund_due_vnd,
      },
    },
    lines: linesRes.rows.map((l) => ({
      lineId: l.id,
      productId: l.product_id,
      name: l.product_name_snapshot,
      image: l.image_url_snapshot,
      unit: l.unit_label_snapshot,
      profile: l.product_profile_snapshot??{},
      saleMode: l.sale_mode,
      substitutionPolicy: l.substitution_policy_snapshot,
      isMustHave: l.is_must_have,
      agreed: {
        qty: l.ordered_qty,
        estimatedGrams: l.ordered_grams,
        unitPriceVnd: l.agreed_unit_price_vnd,
        pricePerKgVnd: l.agreed_price_per_kg_vnd,
        lineTotalVnd: l.agreed_line_total_vnd,
      },
      fulfilled: {
        qty: l.fulfilled_qty,
        actualGrams: l.fulfilled_grams,
        lineTotalVnd: l.fulfilled_line_total_vnd,
        resolution: l.shortage_resolution,
      },
      refund: {
        netPaidCapVnd: l.net_customer_paid_line_vnd,
        refundedQty: l.refunded_qty,
        refundedAmountVnd: l.refunded_amount_vnd,
      },
    })),
    pendingConfirmations: confRes.rows.map((c) => ({
      id: c.id,
      confirmationType: c.confirmation_type,
      orderItemId: c.order_item_id,
      status: c.status,
      expiresAt: c.expires_at,
      previousPayableVnd: c.previous_payable_vnd,
      proposedPayableVnd: c.proposed_payable_vnd,
      priceDeltaVnd: c.price_delta_vnd,
      proposalPayload: c.proposal_payload,
    })),
    returns: retRes.rows.map((r) => ({
      id: r.id,
      returnType: r.return_type,
      reasonCategory: r.reason_category,
      status: r.status,
      approvedRefundVnd: r.approved_refund_vnd,
      payoutRef: r.payout_ref || undefined,
      createdAt: r.created_at,
      approvedAt: r.approved_at || undefined,
      completedAt: r.completed_at || undefined,
    })),
    tickets: tktRes.rows.map((t) => ({
      id: t.id,
      orderId: t.order_id,
      orderItemId: t.order_item_id || undefined,
      category: t.category,
      status: t.status,
      subject: t.subject,
      resolutionSummary: t.resolution_summary || undefined,
      createdAt: t.created_at,
      updatedAt: t.updated_at,
    })),
    history: histRes.rows.map((h) => ({
      status: h.to_order_status,
      at: h.created_at,
      actor: h.actor_type,
      reason: h.reason || undefined,
    })),
    createdAt: o.created_at,
  };
}

function assertBuyerOwnsOrder(orderRow, session) {
  const ownsByCustomer =
    session.customer_id && orderRow.buyer_customer_id && orderRow.buyer_customer_id === session.customer_id;
  const ownsBySession = orderRow.buyer_session_id && orderRow.buyer_session_id === session.id;
  if (!ownsByCustomer && !ownsBySession) {
    throw new DomainError('ORDER_NOT_FOUND', 'Không tìm thấy đơn hàng thuộc phiên này.', 404);
  }
}

export function storefrontRouter(pool) {
  const router = Router();

  // 1. Bootstrap buyer session
  router.post(
    '/sessions/bootstrap',
    wrap(async (req, res) => {
      const channel = ['zalo_mini_app', 'web_mobile', 'web_desktop'].includes(req.body?.channel)
        ? req.body.channel
        : 'zalo_mini_app';
      const rawToken = randomBytes(24).toString('hex');
      const { rows } = await pool.query(
        `INSERT INTO public.customer_sessions (token_hash, channel, expires_at)
         VALUES ($1, $2, now() + interval '30 days')
         RETURNING id, expires_at`,
        [sha256(rawToken), channel]
      );
      res.status(201).json({ sessionToken: rawToken, expiresAt: rows[0].expires_at });
    })
  );

  // Account identity is unavailable until verified server-side against Zalo.
  // Client-supplied user IDs/tokens must never grant account-wide order access.
  for (const route of ['/auth/zalo-verify', '/sessions/claim-guest-orders']) {
    router.post(route, wrap(async () => {
      throw new DomainError('IDENTITY_VERIFICATION_UNAVAILABLE',
        'Liên kết tài khoản chưa khả dụng. Bạn vẫn có thể mua và theo dõi đơn trong phiên hiện tại.', 503);
    }));
  }

  // 4. Lost-session single order lookup
  router.post(
    '/orders/lookup-verify',
    wrap(async (req, res) => {
      const orderId = String(req.body?.orderId || '').trim().toUpperCase();
      const phone = normalizeVnPhone(req.body?.recipientPhone || '');
      if (!/^KM\d{6}-\d+$/.test(orderId) || !/^0[35789]\d{8}$/.test(phone)) {
        throw new DomainError('INVALID_LOOKUP', 'Nhập đúng mã đơn KM... và số điện thoại 10 chữ số.', 400);
      }
      const session = await resolveBuyerSession(pool, req, false);
      const { rows } = await pool.query('SELECT id, recipient_phone, buyer_session_id, buyer_customer_id FROM public.orders WHERE id = $1', [orderId]);
      if (!rows[0] || rows[0].buyer_session_id !== session.id || normalizeVnPhone(rows[0].recipient_phone) !== phone) {
        throw new DomainError('ORDER_NOT_FOUND', 'Không tìm thấy đơn khớp thông tin xác minh.', 404);
      }
      res.json({ order: await loadFormattedOrder(pool, orderId) });
    })
  );

  // 5. Published Policies & Product Reviews & Loyalty
  router.get(
    '/policies',
    wrap(async (_req, res) => {
      const { rows } = await pool.query(
        `SELECT policy_type, version_number, title, content_markdown, effective_from
         FROM public.policy_versions
         WHERE status = 'published'
         ORDER BY policy_type ASC`
      );
      res.json({ policies: rows });
    })
  );

  router.get(
    '/products/:productId/reviews',
    wrap(async (req, res) => {
      const { rows } = await pool.query(
        `SELECT id, product_id, display_name, rating, comment, staff_reply, created_at
         FROM public.product_reviews
         WHERE product_id = $1 AND status = 'approved'
         ORDER BY created_at DESC
         LIMIT 20`,
        [req.params.productId]
      );
      res.json({ reviews: rows });
    })
  );

  router.get(
    '/loyalty/me',
    wrap(async (req, res) => {
      const session = await resolveBuyerSession(pool, req, false);
      if (!session.customer_id) return res.json({ enabled: false });
      const { rows: accRows } = await pool.query(
        `SELECT a.points_balance, a.lifetime_spent_vnd, t.id AS tier_id, t.name AS tier_name, t.min_lifetime_spend_vnd, t.earn_multiplier
         FROM public.loyalty_accounts a
         JOIN public.loyalty_tiers t ON t.id = a.tier_id
         WHERE a.customer_id = $1`,
        [session.customer_id]
      );
      if (!accRows[0]) return res.json({ enabled: false });
      const { rows: ledger } = await pool.query(
        `SELECT id, entry_type, points_delta, reason, order_id, created_at
         FROM public.loyalty_ledger
         WHERE customer_id = $1
         ORDER BY created_at DESC
         LIMIT 15`,
        [session.customer_id]
      );
      const a = accRows[0];
      res.json({
        enabled: true,
        pointsBalance: a.points_balance,
        lifetimeSpentVnd: Number(a.lifetime_spent_vnd),
        pointValueVnd: 1000,
        tier: {
          id: a.tier_id,
          name: a.tier_name,
          minSpend: Number(a.min_lifetime_spend_vnd),
          bonusRate: Number(a.earn_multiplier),
        },
        nextTier: null,
        ledger,
      });
    })
  );

  if (scheduledDeliveryEnabled()) mountDelivery(router, pool, wrap, resolveBuyerSession);

  // 6. Checkout Quote (stored in Supabase checkout_quotes)
  router.post(
    '/checkout/quote',
    wrap(async (req, res) => {
      const session = await resolveBuyerSession(pool, req, true);
      const branch = await resolveDefaultBranch(pool, req.body?.branchId);
      if (!branch.accepting_new_orders) {
        throw new DomainError(
          'BRANCH_PAUSED',
          branch.pause_reason
            ? `Cửa hàng đang tạm ngưng nhận đơn: ${branch.pause_reason}`
            : 'Cửa hàng đang tạm ngưng nhận đơn mới.',
          409
        );
      }

      const fulfillmentMethod = req.body?.fulfillmentMethod === 'counter_pickup' ? 'counter_pickup' : 'delivery';
      const delivery = fulfillmentMethod === 'delivery' && (scheduledDeliveryEnabled() || req.body?.delivery)
        ? await validateDelivery(pool, { input: req.body?.delivery, sessionId: session.id, branchId: branch.id })
        : null;
      const quote = await computeQuoteData(pool, {
        branchId: branch.id,
        items: req.body?.items || [],
        promoCode: req.body?.promoCode ?? req.body?.coupon ?? '',
        fulfillmentMethod,
        deliveryArea: delivery?.areaName ?? req.body?.deliveryArea ?? '',
        delivery,
        deliveryAddress:req.body?.deliveryAddress,
      });

      quote.fingerprint = sha256(JSON.stringify([session.id, quote.fingerprint]));
      const savedQuote = await pool.query(
        `INSERT INTO public.checkout_quotes (
           fingerprint, buyer_session_id, buyer_customer_id, branch_id, fulfillment_method,
           delivery_zone_id, items_snapshot, default_oos_action, allow_underweight_pct,
           allow_overweight_pct, order_overage_cap_vnd, promo_code, subtotal_vnd,
           promo_discount_vnd, shipping_fee_vnd, payable_vnd, freeship_qualified, promo_qualified,
           expires_at
         ) VALUES (
           $1, $2, $3, $4, $5, $6, $7::jsonb, $8, $9, $10, $11, $12, $13, $14, $15, $16, $17, $18,
           now() + interval '15 minutes'
         )
         ON CONFLICT (fingerprint) DO UPDATE SET expires_at = now() + interval '15 minutes'
         RETURNING expires_at`,
        [
          quote.fingerprint,
          session.id,
          session.customer_id,
          branch.id,
          quote.fulfillmentMethod,
          quote.zoneId,
          JSON.stringify(quote.items),
          ['remove_item', 'substitute_preapproved', 'ask_me'].includes(req.body?.defaultOosAction)
            ? req.body.defaultOosAction
            : 'remove_item',
          Number(req.body?.allowUnderweightPct ?? 5),
          Number(req.body?.allowOverweightPct ?? 0),
          Math.max(0, Math.trunc(Number(req.body?.orderOverageCapVnd ?? 0))),
          quote.coupon || null,
          quote.subtotal,
          quote.discount,
          quote.shipping,
          quote.total,
          quote.freeshipQualified,
          quote.promoQualified,
        ]
      );

      const expiresAt = savedQuote.rows[0].expires_at;
      res.json({ ...quote, expiresAt, ...(delivery && { delivery: {
        areaId: delivery.areaId, slotId: delivery.slotId, verificationId: delivery.verificationId,
        expiresAt: delivery.expiresAt, startsAt: delivery.startsAt, endsAt: delivery.endsAt,
      } }) });
    })
  );

  // 7. Commit Order Atomically on Supabase PostgreSQL
  router.post(
    '/orders',
    wrap(async (req, res) => {
      const session = await resolveBuyerSession(pool, req, false);
      const idemKey = String(req.get('Idempotency-Key') || '').trim();
      if (!idemKey || idemKey.length > 160) {
        throw new DomainError('MISSING_IDEMPOTENCY_KEY', 'Thiếu khóa chống gửi trùng Idempotency-Key.', 400);
      }
      if (idemKey.startsWith('LOCAL-')) {
        throw new DomainError('TRIAL_INTENT_BLOCKED', 'Không chấp nhận đơn thử LOCAL-... trên hệ thống bán thật.', 400);
      }

      if (req.get('X-Contract-Version') !== '1') {
        throw new DomainError('INVALID_CONTRACT_VERSION', 'Cập nhật ứng dụng trước khi gửi đơn.', 400);
      }

      const recipient = req.body?.recipient || req.body?.customer || {};
      const name = String(recipient.name || '').trim();
      const phone = normalizeVnPhone(recipient.phone || '');
      const fulfillmentMethod = req.body?.fulfillmentMethod === 'counter_pickup' ? 'counter_pickup' : 'delivery';
      const address =
        fulfillmentMethod === 'counter_pickup' && !String(recipient.address || '').trim()
          ? 'Nhận trực tiếp tại cửa hàng Konni Mart'
          : String(recipient.address || '').trim();
      const note = String(recipient.note || '').trim().slice(0, 500);

      if (name.length < 2 || name.length > 100) {
        throw new DomainError('INVALID_RECIPIENT', 'Kiểm tra thông tin người nhận.', 400, [
          { field: 'name', message: 'Nhập họ tên từ 2 đến 100 ký tự.' },
        ]);
      }
      if (!/^0[35789]\d{8}$/.test(phone)) {
        throw new DomainError('INVALID_RECIPIENT', 'Kiểm tra số điện thoại người nhận.', 400, [
          { field: 'phone', message: 'Nhập số điện thoại Việt Nam gồm 10 chữ số.' },
        ]);
      }
      if (fulfillmentMethod === 'delivery' && (address.length < 10 || address.length > 300)) {
        throw new DomainError('INVALID_RECIPIENT', 'Kiểm tra địa chỉ nhận hàng.', 400, [
          { field: 'address', message: 'Nhập địa chỉ đầy đủ từ 10 đến 300 ký tự.' },
        ]);
      }

      const legacyPayloadHash = sha256(
        JSON.stringify({
          items: req.body?.items || [],
          phone,
          address,
          promoCode: req.body?.promoCode ?? req.body?.coupon ?? '',
          fulfillmentMethod,
        })
      );

      const expectedFp = String(req.body?.expectedFingerprint || req.body?.quoteFingerprint || '').trim();
      const payloadHash = 'v2:' + sha256(JSON.stringify({
        legacyPayloadHash,
        name,
        note,
        branchId: req.body?.branchId ?? null,
        deliveryArea: req.body?.deliveryArea ?? '',
        delivery: req.body?.delivery ?? null,
        expectedFp,
        defaultOosAction: req.body?.defaultOosAction ?? 'remove_item',
        allowUnderweightPct: req.body?.allowUnderweightPct ?? 5,
        allowOverweightPct: req.body?.allowOverweightPct ?? 0,
        lineOverageCapVnd: req.body?.lineOverageCapVnd ?? 0,
        orderOverageCapVnd: req.body?.orderOverageCapVnd ?? 0,
      }));

      const createdOrderId = await withTransaction(pool, async (db) => {
        // Claim the key before reading stock. The unique index makes concurrent retries wait for the original transaction.
        await db.query(
          `INSERT INTO public.order_requests (buyer_session_id, idempotency_key, contract_version, payload_hash, response_status)
           VALUES ($1, $2, 1, $3, 202)
           ON CONFLICT (buyer_session_id, idempotency_key) DO NOTHING`,
          [session.id, idemKey, payloadHash]
        );
        const existingReq = await db.query(
          `SELECT payload_hash, order_id
           FROM public.order_requests
           WHERE buyer_session_id = $1 AND idempotency_key = $2
           FOR UPDATE`,
          [session.id, idemKey]
        );
        if (existingReq.rowCount > 0) {
          const storedHash = existingReq.rows[0].payload_hash;
          const matchingHash = storedHash.startsWith('v2:') ? payloadHash : legacyPayloadHash;
          if (storedHash !== matchingHash) {
            throw new DomainError('IDEMPOTENCY_CONFLICT', 'Khóa yêu cầu đã được dùng cho giỏ hàng khác.', 409);
          }
          if (existingReq.rows[0].order_id) {
            return { orderId: existingReq.rows[0].order_id, replayed: true };
          }
        }

        const branch = await resolveDefaultBranch(db, req.body?.branchId);
        if (!branch.accepting_new_orders) {
          throw new DomainError(
            'BRANCH_PAUSED',
            branch.pause_reason
              ? `Cửa hàng đang tạm ngưng nhận đơn: ${branch.pause_reason}`
              : 'Cửa hàng đang tạm ngưng nhận đơn mới.',
            409
          );
        }

        const cfgRes = await db.query(
          'SELECT confirm_sla_minutes FROM public.branch_operational_configs WHERE branch_id = $1',
          [branch.id]
        );
        const confirmSlaMin = cfgRes.rows[0]?.confirm_sla_minutes ?? 10;

        const delivery = fulfillmentMethod === 'delivery' && (scheduledDeliveryEnabled() || req.body?.delivery)
          ? await validateDelivery(db, { input: req.body?.delivery, sessionId: session.id, branchId: branch.id, address })
          : null;
        if(req.body?.deliveryAddress!==undefined&&normalizeZoneText(req.body.deliveryAddress)!==normalizeZoneText(address))throw new DomainError('ADDRESS_VERIFICATION_EXPIRED','Địa chỉ nhận hàng đã thay đổi. Hãy tính lại phí.',409);
        const quote = await computeQuoteData(db, {
          branchId: branch.id,
          items: req.body?.items || [],
          promoCode: req.body?.promoCode ?? req.body?.coupon ?? '',
          fulfillmentMethod,
          deliveryArea: delivery?.areaName ?? req.body?.deliveryArea ?? '',
          delivery,
          lockStock: true,
          deliveryAddress:address,
          bindAddress:req.body?.deliveryAddress!==undefined,
        });

        if (!expectedFp) {
          throw new DomainError('QUOTE_REQUIRED', 'Kiểm tra phí và tổng tiền trước khi đặt hàng.', 409);
        }
        if (expectedFp !== sha256(JSON.stringify([session.id, quote.fingerprint]))) {
          throw new DomainError(
            'QUOTE_CHANGED',
            'Giá, quy cách hoặc ưu đãi vừa thay đổi. Vui lòng kiểm tra thông tin và tổng mới trước khi xác nhận.',
            409
          );
        }

        const savedQuote = await db.query(
          `SELECT 1 FROM public.checkout_quotes
           WHERE fingerprint = $1 AND buyer_session_id = $2 AND expires_at > clock_timestamp()`,
          [expectedFp, session.id]
        );
        if (!savedQuote.rowCount) {
          throw new DomainError('QUOTE_EXPIRED', 'Báo giá đã hết hạn. Vui lòng kiểm tra lại tổng tiền.', 409);
        }

        const seqRes = await db.query("SELECT floor(random() * 9000 + 1000)::int AS rand_part, nextval(pg_get_serial_sequence('public.orders', 'order_number')) AS seq");
        const orderId = `KM${formatVnDateStamp()}-${String(seqRes.rows[0].seq).padStart(4, '0')}`;

        // Lock & reserve central stock
        await reserveOnlineStock(db, {
          branchId: branch.id,
          items: quote.items.map((l) => ({ productId: l.productId, qty: l.quantity })),
          orderId,
          actorLabel: session.customer_id ? `customer:${session.customer_id}` : `session:${session.id}`,
        });

        // Lock & redeem promotion if applied
        if (quote.coupon) {
          const promoUpd = await db.query(
            `UPDATE public.promotions
             SET used_count = used_count + 1, updated_at = now()
             WHERE code = $1 AND active = true AND (max_total_uses IS NULL OR used_count < max_total_uses)
               AND (starts_at IS NULL OR starts_at<=clock_timestamp()) AND (expires_at IS NULL OR expires_at>clock_timestamp())
               AND (applicable_branch_ids IS NULL OR $2=ANY(applicable_branch_ids)) AND min_subtotal_vnd<=$3
               AND (CASE WHEN promo_type='percent' THEN CASE WHEN max_discount_vnd>0 THEN LEAST(floor($3::numeric*percent_off/100),max_discount_vnd) ELSE floor($3::numeric*percent_off/100) END
                 WHEN promo_type='fixed' THEN LEAST(fixed_amount_vnd,$3) WHEN promo_type='freeship' THEN 0 ELSE -1 END)=$4
             RETURNING code`,
            [quote.coupon,branch.id,quote.subtotal,quote.discount]
          );
          if (promoUpd.rowCount === 0) {
            throw new DomainError('PROMO_EXHAUSTED', `Mã ưu đãi ${quote.coupon} vừa hết lượt.`, 409);
          }
        }

        const defaultOosAction = ['remove_item', 'substitute_preapproved', 'ask_me'].includes(req.body?.defaultOosAction)
          ? req.body.defaultOosAction
          : 'remove_item';
        const allowUnderweightPct = Number(req.body?.allowUnderweightPct ?? 5);
        const allowOverweightPct = Number(req.body?.allowOverweightPct ?? 0);
        const orderOverageCapVnd = Math.max(0, Math.trunc(Number(req.body?.orderOverageCapVnd ?? 0)));
        const lineOverageCapVnd = Math.max(0, Math.trunc(Number(req.body?.lineOverageCapVnd ?? 0)));

        const slotCapacityId = delivery ? await reserveDeliverySlot(db, branch.id, delivery) : null;
        const recipientSnapshot = {
          name,
          phone,
          address,
          note,
          deliveryArea: delivery?.areaName ?? req.body?.deliveryArea ?? '',
          ...(delivery && { delivery: {
            areaId: delivery.areaId, slotId: delivery.slotId,
            startsAt: delivery.startsAt, endsAt: delivery.endsAt,
          } }),
        };

        await db.query(
          `INSERT INTO public.orders (
             id, branch_id, source_channel, fulfillment_method,
             buyer_customer_id, buyer_session_id,
             recipient_name, recipient_phone, delivery_address, delivery_note,
             delivery_zone_id, initial_recipient_snapshot, current_recipient_snapshot,
             order_status, fulfillment_status, payment_method, payment_status, cod_reconciliation_status,
             default_oos_action, allow_underweight_pct, allow_overweight_pct, order_overage_cap_vnd,
             freeship_qualified_at_commit, promo_qualified_at_commit, promo_code,
             agreed_subtotal_vnd, agreed_discount_vnd, agreed_shipping_vnd, agreed_payable_vnd,
             fulfilled_subtotal_vnd, final_discount_vnd, final_shipping_vnd, final_payable_vnd,
             confirm_due_at, pack_due_at, slot_capacity_id
           ) VALUES (
             $1, $2, 'zalo_mini_app', $3,
             $4, $5,
             $6, $7, $8, $9,
             $10, $11::jsonb, $11::jsonb,
             'pending', 'unassigned', 'cod', 'unpaid', 'pending_collection',
             $12, $13, $14, $15,
             $16, $17, $18,
             $19, $20, $21, $22,
             $19, $20, $21, $22,
             now() + ($23 || ' minutes')::interval,
             COALESCE($25::timestamptz, now() + interval '45 minutes'), $24
           )`,
          [
            orderId,
            branch.id,
            fulfillmentMethod,
            session.customer_id,
            session.id,
            name,
            phone,
            address,
            note,
            quote.zoneId,
            JSON.stringify(recipientSnapshot),
            defaultOosAction,
            allowUnderweightPct,
            allowOverweightPct,
            orderOverageCapVnd,
            quote.freeshipQualified,
            quote.promoQualified,
            quote.coupon || null,
            quote.subtotal,
            quote.discount,
            quote.shipping,
            quote.total,
            String(confirmSlaMin),
            slotCapacityId,
            delivery?.startsAt ?? null,
          ]
        );

        let allocatedSoFar = 0;
        for (let idx = 0; idx < quote.items.length; idx++) {
          const line = quote.items[idx];
          const isLast = idx === quote.items.length - 1;
          const lineDiscount =
            quote.discount === 0 || quote.subtotal === 0
              ? 0
              : isLast
                ? quote.discount - allocatedSoFar
                : Math.floor((quote.discount * line.total) / quote.subtotal);
          allocatedSoFar += lineDiscount;
          const netCap = Math.max(line.total - lineDiscount, 0);

          await db.query(
            `INSERT INTO public.order_items (
               order_id, line_no, product_id, sku_snapshot, product_name_snapshot, unit_label_snapshot,
               image_url_snapshot, sale_mode, storage_mode, substitution_policy_snapshot,
               is_must_have, ordered_qty, ordered_grams, agreed_unit_price_vnd, agreed_price_per_kg_vnd,
               agreed_line_total_vnd, line_overage_cap_vnd, preapproved_sub_product_id, preapproved_sub_max_price_vnd,
               reserved_qty_held, fulfilled_qty, fulfilled_grams, fulfilled_line_total_vnd,
               allocated_discount_vnd, net_customer_paid_line_vnd
             ) VALUES (
               $1, $2, $3, $4, $5, $6,
               $7, $8, $9, $10,
               $11, $12, $13, $14, $15,
               $16, $17, $18, $19,
               $12, $12, $13, $16,
               $20, $21
             )`,
            [
              orderId,
              idx + 1,
              line.productId,
              line.skuCode,
              line.name,
              line.unit,
              line.image,
              line.saleMode,
              line.storageMode,
              line.substitutionPolicy,
              line.isMustHave,
              line.quantity,
              line.estimatedGrams,
              line.price,
              line.pricePerKgVnd,
              line.total,
              lineOverageCapVnd,
              line.preapprovedSubProductId,
              line.preapprovedSubMaxPriceVnd,
              lineDiscount,
              netCap,
            ]
          );
          await db.query('UPDATE public.order_items SET product_profile_snapshot=$3::jsonb WHERE order_id=$1 AND line_no=$2',[orderId,idx+1,JSON.stringify(line.profile)]);
        }

        if (quote.coupon) {
          await db.query(
            `INSERT INTO public.promotion_redemptions (promotion_code, order_id, buyer_customer_id, discount_amount_vnd)
             VALUES ($1, $2, $3, $4)`,
            [quote.coupon, orderId, session.customer_id, quote.discount]
          );
        }

        await db.query(
          `INSERT INTO public.order_status_history (order_id, from_order_status, to_order_status, from_fulfillment_status, to_fulfillment_status, actor_type, actor_label, reason)
           VALUES ($1, NULL, 'pending', NULL, 'unassigned', 'customer', $2, 'Khách đặt đơn mới')`,
          [orderId, name]
        );

        await db.query(
          `INSERT INTO public.outbox_events (branch_id, event_type, aggregate_type, aggregate_id, payload)
           VALUES ($1, 'order.created', 'order', $2, $3::jsonb)`,
          [branch.id, orderId, JSON.stringify({ orderId, payableVnd: quote.total, createdAt: new Date().toISOString() })]
        );

        await db.query(
          `UPDATE public.order_requests SET order_id = $3, response_status = 201
           WHERE buyer_session_id = $1 AND idempotency_key = $2`,
          [session.id, idemKey, orderId]
        );

        return { orderId, replayed: false };
      });

      const formatted = await loadFormattedOrder(pool, createdOrderId.orderId);
      res.status(createdOrderId.replayed ? 200 : 201).json({ ...formatted,
        requestContext: { version: 1, idempotencyKey: idemKey, branchId: formatted.branchId },
      });
    })
  );

  // 8. Crash / Network Recovery Lookup
  router.get(
    '/order-requests/:idempotencyKey',
    wrap(async (req, res) => {
      const session = await resolveBuyerSession(pool, req, false);
      const { rows } = await pool.query(
        `SELECT order_id FROM public.order_requests
         WHERE buyer_session_id = $1 AND idempotency_key = $2`,
        [session.id, req.params.idempotencyKey]
      );
      if (!rows[0]) return res.json({ status: 'not_found', order: null });
      if (!rows[0].order_id) return res.json({ status: 'processing', order: null });
      const order = await loadFormattedOrder(pool, rows[0].order_id);
      res.json({ status: 'completed', order: { ...order,
        requestContext: { version: 1, idempotencyKey: req.params.idempotencyKey, branchId: order.branchId },
      } });
    })
  );

  // 9. List & Detail Buyer Orders
  router.get(
    '/orders',
    wrap(async (req, res) => {
      const session = await resolveBuyerSession(pool, req, false);
      const { rows } = session.customer_id
        ? await pool.query(
            `SELECT id FROM public.orders
             WHERE buyer_customer_id = $1 OR (buyer_session_id = $2 AND buyer_customer_id IS NULL)
             ORDER BY created_at DESC
             LIMIT 50`,
            [session.customer_id, session.id]
          )
        : await pool.query(
            `SELECT id FROM public.orders
             WHERE buyer_session_id = $1
             ORDER BY created_at DESC
             LIMIT 50`,
            [session.id]
          );

      const orders = [];
      for (const r of rows) {
        orders.push(await loadFormattedOrder(pool, r.id));
      }
      res.json({ orders });
    })
  );

  router.get(
    '/orders/:id',
    wrap(async (req, res) => {
      const session = await resolveBuyerSession(pool, req, false);
      const { rows } = await pool.query('SELECT id, buyer_session_id, buyer_customer_id FROM public.orders WHERE id = $1', [
        req.params.id,
      ]);
      if (!rows[0]) throw new DomainError('ORDER_NOT_FOUND', 'Không tìm thấy đơn hàng.', 404);
      assertBuyerOwnsOrder(rows[0], session);
      res.json(await loadFormattedOrder(pool, req.params.id));
    })
  );

  // 10. Customer Confirmation Decision (Substitution / Actual Weight)
  router.post(
    '/orders/:id/confirmations/:cid/respond',
    wrap(async (req, res) => {
      const session = await resolveBuyerSession(pool, req, false);
      const decision = String(req.body?.decision || '');
      if (!['accept_substitution', 'accept_weight', 'remove_item', 'reject'].includes(decision)) {
        throw new DomainError('INVALID_DECISION', 'Lựa chọn xác nhận không hợp lệ.', 400);
      }

      await withTransaction(pool, async (db) => {
        const { rows: ordRows } = await db.query('SELECT * FROM public.orders WHERE id = $1 FOR UPDATE', [req.params.id]);
        const order = ordRows[0];
        if (!order) throw new DomainError('ORDER_NOT_FOUND', 'Không tìm thấy đơn hàng.', 404);
        assertBuyerOwnsOrder(order, session);

        const { rows: confRows } = await db.query(
          'SELECT * FROM public.order_customer_confirmations WHERE id = $1 AND order_id = $2 FOR UPDATE',
          [req.params.cid, order.id]
        );
        const conf = confRows[0];
        if (!conf) throw new DomainError('CONFIRMATION_NOT_FOUND', 'Không tìm thấy yêu cầu xác nhận.', 404);
        if (conf.status !== 'pending') return;
        if (new Date(conf.expires_at).getTime() <= Date.now()) {
          throw new DomainError('CONFIRMATION_EXPIRED', 'Đã quá thời hạn phản hồi; cửa hàng đang xử lý theo quy tắc dự phòng.', 409);
        }

        const mappedStatus =
          decision === 'remove_item'
            ? 'remove_item'
            : decision === 'reject'
              ? 'rejected'
              : 'accepted';

        await db.query(
          `UPDATE public.order_customer_confirmations
           SET status = $1, responded_at = now()
           WHERE id = $2`,
          [mappedStatus, conf.id]
        );

        if (conf.order_item_id) {
          const payload = conf.proposal_payload || {};
          if (decision === 'accept_weight' && payload.actualGrams != null) {
            const { rows: itemRows } = await db.query('SELECT * FROM public.order_items WHERE id = $1 FOR UPDATE', [
              conf.order_item_id,
            ]);
            const item = itemRows[0];
            const newLineTotal = Math.round(((item.agreed_price_per_kg_vnd || 0) * Number(payload.actualGrams)) / 1000);
            await db.query(
              `UPDATE public.order_items
               SET fulfilled_grams = $1,
                   fulfilled_line_total_vnd = $2,
                   shortage_resolution = 'weight_adjusted_approved',
                   line_status = 'picked_full'
               WHERE id = $3`,
              [Number(payload.actualGrams), newLineTotal, item.id]
            );
          } else if (decision === 'remove_item') {
            await db.query(
              `UPDATE public.order_items
               SET fulfilled_qty = 0,
                   fulfilled_grams = 0,
                   fulfilled_line_total_vnd = 0,
                   shortage_resolution = 'removed',
                   line_status = 'removed'
               WHERE id = $1`,
              [conf.order_item_id]
            );
          } else if (decision === 'accept_substitution') {
            const newLineTotal = Number(payload.proposedUnitPriceVnd || 0) * Number(payload.proposedQty || 1);
            await db.query(
              `UPDATE public.order_items
               SET fulfilled_line_total_vnd = $1,
                   shortage_resolution = 'substituted_approved',
                   line_status = 'substituted'
               WHERE id = $2`,
              [newLineTotal, conf.order_item_id]
            );
          }
        }

        // Recompute order fulfilled totals while preserving store-locked freeship & promo qualification!
        const { rows: sumRows } = await db.query(
          'SELECT COALESCE(SUM(fulfilled_line_total_vnd), 0)::int AS fulfilled_sub FROM public.order_items WHERE order_id = $1',
          [order.id]
        );
        const newSub = sumRows[0].fulfilled_sub;
        const finalShip = order.freeship_qualified_at_commit ? 0 : order.agreed_shipping_vnd;
        const finalDisc = Math.min(order.final_discount_vnd, newSub);
        const finalPayable = Math.max(newSub - finalDisc - order.final_points_discount_vnd + finalShip, 0);

        const stillPending = await db.query(
          "SELECT 1 FROM public.order_customer_confirmations WHERE order_id = $1 AND status = 'pending'",
          [order.id]
        );

        await db.query(
          `UPDATE public.orders
           SET fulfilled_subtotal_vnd = $1,
               final_discount_vnd = $2,
               final_shipping_vnd = $3,
               final_payable_vnd = $4,
               fulfillment_status = CASE WHEN $5::boolean THEN 'awaiting_customer' ELSE 'picking' END,
               version = version + 1,
               updated_at = now()
           WHERE id = $6`,
          [newSub, finalDisc, finalShip, finalPayable, stillPending.rowCount > 0, order.id]
        );
      });

      res.json(await loadFormattedOrder(pool, req.params.id));
    })
  );

  // 11. Stage-Aware Cancellation (Policy Section 5)
  router.post(
    '/orders/:id/cancel',
    wrap(async (req, res) => {
      const session = await resolveBuyerSession(pool, req, false);
      const reason = String(req.body?.reason || 'Khách hủy đơn trên ứng dụng').trim().slice(0, 300);

      const statusCode = await withTransaction(pool, async (db) => {
        const { rows } = await db.query('SELECT * FROM public.orders WHERE id = $1 FOR UPDATE', [req.params.id]);
        const order = rows[0];
        if (!order) throw new DomainError('ORDER_NOT_FOUND', 'Không tìm thấy đơn hàng.', 404);
        assertBuyerOwnsOrder(order, session);

        if (order.order_status === 'cancelled' || order.order_status === 'cancel_requested') {
          return 200;
        }
        if (['out_for_delivery', 'delivered'].includes(order.fulfillment_status) || order.order_status === 'completed') {
          throw new DomainError('CANNOT_CANCEL_STAGE', 'Đơn đang giao hoặc đã hoàn tất, không thể hủy trực tiếp.', 409);
        }

        // Unassigned -> instant cancel & single stock release
        if (order.fulfillment_status === 'unassigned') {
          const { rows: itemRows } = await db.query(
            'SELECT product_id, reserved_qty_held FROM public.order_items WHERE order_id = $1',
            [order.id]
          );
          await releaseOrQuarantineOrderStock(db, {
            branchId: order.branch_id,
            lines: itemRows.map((i) => ({
              productId: i.product_id,
              qty: i.reserved_qty_held,
              disposition: 'restock_sellable',
            })),
            orderId: order.id,
            actorLabel: 'customer_cancel',
          });

          await releaseDeliverySlot(db, order.slot_capacity_id);
          await db.query(
            `UPDATE public.orders
             SET order_status = 'cancelled',
                 cod_reconciliation_status = 'not_applicable',
                 cancel_reason = $1,
                 cancelled_by_type = 'customer',
                 cancelled_at = now(),
                 version = version + 1,
                 updated_at = now()
             WHERE id = $2`,
            [reason, order.id]
          );

          await db.query(
            `INSERT INTO public.order_status_history (order_id, from_order_status, to_order_status, from_fulfillment_status, to_fulfillment_status, actor_type, actor_label, reason)
             VALUES ($1, $2, 'cancelled', $3, $3, 'customer', 'Khách hàng', $4)`,
            [order.id, order.order_status, order.fulfillment_status, reason]
          );
          return 200;
        }

        // Already picking / packed -> submit cancel request to Shift Lead
        await db.query(
          `INSERT INTO public.order_cancel_requests (order_id, requested_by_type, requested_reason, stage_at_request)
           VALUES ($1, 'customer', $2, $3)`,
          [order.id, reason, order.fulfillment_status]
        );
        await db.query(
          `UPDATE public.orders
           SET order_status = 'cancel_requested',
               version = version + 1,
               updated_at = now()
           WHERE id = $1`,
          [order.id]
        );
        await db.query(
          `INSERT INTO public.order_status_history (order_id, from_order_status, to_order_status, from_fulfillment_status, to_fulfillment_status, actor_type, actor_label, reason)
           VALUES ($1, $2, 'cancel_requested', $3, $3, 'customer', 'Khách hàng', $4)`,
          [order.id, order.order_status, order.fulfillment_status, reason]
        );
        return 202;
      });

      res.status(statusCode).json(await loadFormattedOrder(pool, req.params.id));
    })
  );

  // 12. Rebuy Preview & Support / Tickets / Returns / Reviews
  router.post(
    '/orders/:id/rebuy-preview',
    wrap(async (req, res) => {
      const session = await resolveBuyerSession(pool, req, false);
      const { rows: ordRows } = await pool.query('SELECT * FROM public.orders WHERE id = $1', [req.params.id]);
      const order = ordRows[0];
      if (!order) throw new DomainError('ORDER_NOT_FOUND', 'Không tìm thấy đơn hàng.', 404);
      assertBuyerOwnsOrder(order, session);

      const { rows: items } = await pool.query(
        `SELECT
           oi.product_id, oi.product_name_snapshot, oi.unit_label_snapshot, oi.image_url_snapshot,
           oi.agreed_unit_price_vnd, oi.ordered_qty,
           p.name AS current_name, p.unit_label AS current_unit, p.image_url AS current_image, p.active, p.product_group_id,p.variant_label,p.sku_code,p.category_id,p.substitution_policy,
           COALESCE(bp.promo_price_vnd, bp.regular_price_vnd, p.base_price_vnd) AS current_price_vnd,
           COALESCE(bp.online_available_qty, 0) AS available_stock,
           COALESCE(bp.is_selling, false) AS is_selling
         FROM public.order_items oi
         LEFT JOIN public.products p ON p.id = oi.product_id
         LEFT JOIN public.branch_products bp ON bp.product_id = oi.product_id AND bp.branch_id = $2
         WHERE oi.order_id = $1
         ORDER BY oi.line_no ASC`,
        [order.id, order.branch_id]
      );

      res.json({
        lines: items.map((r) => ({
          productId: r.product_id,
          name: r.current_name || r.product_name_snapshot,
          image: r.current_image || r.image_url_snapshot,
          oldUnit: r.unit_label_snapshot,
          currentUnit: r.current_unit ? productUnit({unit_label:r.current_unit,variant_label:r.variant_label}) : r.unit_label_snapshot,
          oldPriceVnd: r.agreed_unit_price_vnd,
          currentPriceVnd: r.current_price_vnd ?? r.agreed_unit_price_vnd,
          requestedQty: r.ordered_qty,
          availableStock: r.active && r.is_selling && purchaseEligibility({id:r.product_id,name:r.current_name,sku_code:r.sku_code,category_id:r.category_id,unit_label:r.current_unit,product_group_id:r.product_group_id,variant_label:r.variant_label,substitution_policy:r.substitution_policy,unit_price_vnd:r.current_price_vnd}).allowed ? r.available_stock : 0,
          active: Boolean(r.active && r.is_selling && purchaseEligibility({id:r.product_id,name:r.current_name,sku_code:r.sku_code,category_id:r.category_id,unit_label:r.current_unit,product_group_id:r.product_group_id,variant_label:r.variant_label,substitution_policy:r.substitution_policy,unit_price_vnd:r.current_price_vnd}).allowed),
        })),
      });
    })
  );

  router.get(
    '/orders/:id/support',
    wrap(async (req, res) => {
      const session = await resolveBuyerSession(pool, req, false);
      const { rows } = await pool.query('SELECT id, buyer_session_id, buyer_customer_id FROM public.orders WHERE id = $1', [
        req.params.id,
      ]);
      if (!rows[0]) throw new DomainError('ORDER_NOT_FOUND', 'Không tìm thấy đơn hàng.', 404);
      assertBuyerOwnsOrder(rows[0], session);
      const formatted = await loadFormattedOrder(pool, req.params.id);
      res.json({ tickets: formatted.tickets || [], returns: formatted.returns || [] });
    })
  );

  router.post(
    '/orders/:id/tickets',
    wrap(async (req, res) => {
      const session = await resolveBuyerSession(pool, req, false);
      const { rows } = await pool.query('SELECT * FROM public.orders WHERE id = $1', [req.params.id]);
      const order = rows[0];
      if (!order) throw new DomainError('ORDER_NOT_FOUND', 'Không tìm thấy đơn hàng.', 404);
      assertBuyerOwnsOrder(order, session);

      const category = ['missing_item', 'wrong_item', 'damaged', 'late_delivery', 'billing_mismatch', 'other'].includes(
        req.body?.category
      )
        ? req.body.category
        : 'other';
      const subject = String(req.body?.subject || '').trim().slice(0, 200);
      const description = String(req.body?.description || '').trim().slice(0, 1000);
      if (!subject) throw new DomainError('INVALID_TICKET', 'Vui lòng nhập tiêu đề phiếu hỗ trợ.', 400);

      const idemKey = String(req.get('Idempotency-Key') || '').trim() || null;
      const ticketId = `TKT-${formatVnDateStamp()}-${Math.floor(Math.random() * 9000 + 1000)}`;

      const created = await withTransaction(pool, async (db) => {
        if (idemKey) {
          const dup = await db.query('SELECT * FROM public.support_tickets WHERE idempotency_key = $1', [idemKey]);
          if (dup.rows[0]) return dup.rows[0];
        }
        const { rows: tRows } = await db.query(
          `INSERT INTO public.support_tickets (id, idempotency_key, order_id, order_item_id, buyer_customer_id, branch_id, category, subject)
           VALUES ($1, $2, $3, $4, $5, $6, $7, $8)
           RETURNING *`,
          [
            ticketId,
            idemKey,
            order.id,
            req.body?.orderItemId || null,
            session.customer_id,
            order.branch_id,
            category,
            subject,
          ]
        );
        if (description) {
          await db.query(
            `INSERT INTO public.support_ticket_messages (ticket_id, sender_type, body)
             VALUES ($1, 'customer', $2)`,
            [tRows[0].id, description]
          );
        }
        await db.query("UPDATE public.orders SET aftersales_status = 'ticket_open', updated_at = now() WHERE id = $1", [
          order.id,
        ]);
        return tRows[0];
      });

      res.status(201).json({
        id: created.id,
        orderId: created.order_id,
        category: created.category,
        status: created.status,
        subject: created.subject,
        createdAt: created.created_at,
      });
    })
  );

  router.post(
    '/orders/:id/returns',
    wrap(async (req, res) => {
      const session = await resolveBuyerSession(pool, req, false);
      const { rows } = await pool.query('SELECT * FROM public.orders WHERE id = $1', [req.params.id]);
      const order = rows[0];
      if (!order) throw new DomainError('ORDER_NOT_FOUND', 'Không tìm thấy đơn hàng.', 404);
      assertBuyerOwnsOrder(order, session);
      if (order.order_status !== 'completed') {
        throw new DomainError('ORDER_NOT_COMPLETED', 'Chỉ mở yêu cầu đổi trả cho đơn đã giao.', 409);
      }

      const items = Array.isArray(req.body?.items) ? req.body.items : [];
      if (!items.length) throw new DomainError('EMPTY_RETURN_ITEMS', 'Chọn ít nhất một dòng hàng cần khiếu nại.', 400);

      const idemKey = String(req.get('Idempotency-Key') || '').trim() || null;
      const returnId = `RET-${formatVnDateStamp()}-${Math.floor(Math.random() * 9000 + 1000)}`;

      const created = await withTransaction(pool, async (db) => {
        if (idemKey) {
          const dup = await db.query('SELECT * FROM public.order_returns WHERE idempotency_key = $1', [idemKey]);
          if (dup.rows[0]) return dup.rows[0];
        }
        const returnType = ['refund_only', 'return_and_refund', 'redelivery_replacement'].includes(req.body?.returnType)
          ? req.body.returnType
          : 'refund_only';
        const reasonCategory = [
          'missing_item',
          'damaged_spoiled',
          'wrong_item',
          'weight_shortage',
          'late_delivery',
          'changed_mind',
        ].includes(req.body?.reasonCategory)
          ? req.body.reasonCategory
          : 'damaged_spoiled';

        const { rows: rRows } = await db.query(
          `INSERT INTO public.order_returns (id, idempotency_key, order_id, return_type, reason_category, customer_note, requested_by_type)
           VALUES ($1, $2, $3, $4, $5, $6, 'customer')
           RETURNING *`,
          [returnId, idemKey, order.id, returnType, reasonCategory, String(req.body?.customerNote || '').slice(0, 500)]
        );

        for (const it of items) {
          const { rows: lineRows } = await db.query(
            'SELECT * FROM public.order_items WHERE id = $1 AND order_id = $2 FOR UPDATE',
            [it.orderItemId, order.id]
          );
          const line = lineRows[0];
          const qty = Number(it.claimedQty || 0);
          if (!line || !Number.isInteger(qty) || qty < 1 || qty > line.fulfilled_qty - line.refunded_qty) {
            throw new DomainError('RETURN_QTY_EXCEEDED', 'Số lượng yêu cầu hoàn vượt quá số lượng đã giao còn lại.', 409);
          }
          await db.query(
            `INSERT INTO public.order_return_items (return_id, order_item_id, claimed_qty)
             VALUES ($1, $2, $3)`,
            [rRows[0].id, line.id, qty]
          );
        }

        await db.query("UPDATE public.orders SET aftersales_status = 'return_pending', updated_at = now() WHERE id = $1", [
          order.id,
        ]);
        return rRows[0];
      });

      res.status(201).json({
        id: created.id,
        returnType: created.return_type,
        reasonCategory: created.reason_category,
        status: created.status,
        approvedRefundVnd: created.approved_refund_vnd,
        createdAt: created.created_at,
      });
    })
  );

  router.post(
    '/orders/:id/reviews',
    wrap(async (req, res) => {
      const session = await resolveBuyerSession(pool, req, false);
      const { rows } = await pool.query('SELECT * FROM public.orders WHERE id = $1', [req.params.id]);
      const order = rows[0];
      if (!order) throw new DomainError('ORDER_NOT_FOUND', 'Không tìm thấy đơn hàng.', 404);
      assertBuyerOwnsOrder(order, session);

      const productId = String(req.body?.productId || '');
      const rating = Number(req.body?.rating || 5);
      const comment = String(req.body?.comment || '').trim().slice(0, 500);
      if (!productId || !Number.isInteger(rating) || rating < 1 || rating > 5 || !comment) {
        throw new DomainError('INVALID_REVIEW', 'Kiểm tra nội dung đánh giá.', 400);
      }

      const { rows: revRows } = await pool.query(
        `INSERT INTO public.product_reviews (product_id, order_id, customer_id, display_name, rating, comment, status)
         VALUES ($1, $2, $3, $4, $5, $6, 'pending')
         ON CONFLICT (order_id, product_id) DO UPDATE SET
           rating = EXCLUDED.rating,
           comment = EXCLUDED.comment
         RETURNING id, product_id, display_name, rating, comment, created_at`,
        [productId, order.id, session.customer_id, order.recipient_name.split(' ').slice(-1)[0] || 'Khách hàng', rating, comment]
      );
      res.status(201).json(revRows[0]);
    })
  );

  return router;
}

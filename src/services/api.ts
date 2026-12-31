import { requestKey } from './request-key';
import type {
  CartItem,
  Catalog,
  CheckoutAgreements,
  LoyaltyProfile,
  Order,
  OrderConfirmationProposal,
  OrderIntent,
  OrderReturnMilestone,
  OrderSupportBundle,
  Product,
  Promotion,
  PublicReview,
  PublishedPolicy,
  Quote,
  RebuyPreviewLine,
  SupportTicketSummary,
} from '../types';

export function readLocal<T>(key: string, fallback: T): T {
  try {
    return JSON.parse(localStorage.getItem(key) || 'null') ?? fallback;
  } catch {
    return fallback;
  }
}

export function saveLocal(key: string, value: unknown) {
  try {
    localStorage.setItem(key, JSON.stringify(value));
    return true;
  } catch {
    return false;
  }
}

export function clearLocal(key: string) {
  try {
    localStorage.removeItem(key);
  } catch {
    /* Restricted webview. */
  }
}

export class ApiError extends Error {
  constructor(
    message: string,
    public status = 0,
    public code = '',
    public latestQuote?: Quote,
    public details: { field: string; message: string }[] = []
  ) {
    super(message);
  }
}

export const DEFAULT_CHECKOUT_AGREEMENTS: CheckoutAgreements = {
  fulfillmentMethod: 'delivery',
  defaultOosAction: 'remove_item',
  allowUnderweightPct: 5,
  allowOverweightPct: 0,
  lineOverageCapVnd: 0,
  orderOverageCapVnd: 0,
  redeemPoints: 0,
};

// Legacy device-trial key retained ONLY so returning devices can view/delete old LOCAL-... orders (Policy #8)
const DEVICE_ORDERS_KEY = 'konni-device-orders';
const SESSION_TOKEN_KEY = 'vn-session-token';
const VERIFIED_ACCOUNT_KEY = 'vn-verified-account';

export interface VerifiedAccountState {
  customerId: string;
  name: string;
  avatar?: string;
}

export function getApiBaseUrl(): string {
  const runtimeOverride = (globalThis as { __KONNI_API_BASE_URL__?: string }).__KONNI_API_BASE_URL__;
  const raw =
    typeof runtimeOverride === 'string'
      ? runtimeOverride
      : (import.meta.env.VITE_KONNI_API_URL as string | undefined) || '';
  const cleaned = raw.trim().replace(/\/+$/, '');
  return /^https?:\/\//i.test(cleaned) ? cleaned : '';
}

export function isLiveStoreMode(): boolean {
  return true;
}

function getSessionToken(): string {
  return readLocal<string>(SESSION_TOKEN_KEY, '');
}

function setSessionToken(token: string) {
  if (token) saveLocal(SESSION_TOKEN_KEY, token);
  else clearLocal(SESSION_TOKEN_KEY);
}

export function readVerifiedAccount(): VerifiedAccountState | null {
  const v = readLocal<VerifiedAccountState | null>(VERIFIED_ACCOUNT_KEY, null);
  return v && typeof v.customerId === 'string' ? v : null;
}

function deviceEntries(): Record<string, Order> {
  return readLocal<Record<string, Order>>(DEVICE_ORDERS_KEY, {});
}

function persistDeviceEntries(value: Record<string, Order>) {
  if (!saveLocal(DEVICE_ORDERS_KEY, value)) {
    throw new ApiError('Thiết bị chưa cho phép lưu trữ.', 400);
  }
}

function mapProductRecord(p: Record<string, unknown>): Product {
  const price = Number(p.price ?? p.price_vnd ?? p.base_price_vnd ?? 0);
  const originalPrice = Number(p.originalPrice ?? p.compare_at_price_vnd ?? price);
  return {
    id: String(p.id),
    name: String(p.name || ''),
    categoryId: String(p.categoryId ?? p.category_id ?? ''),
    price,
    originalPrice,
    unit: String(p.unit ?? p.unit_label ?? ''),
    image: String(p.imageUrl ?? p.image ?? p.image_url ?? ''),
    origin: String(p.origin || ''),
    tags: Array.isArray(p.tags) ? p.tags.map(String) : [],
    stock: Number(p.stock ?? p.online_available_qty ?? 0),
    rating: Number(p.rating ?? p.rating_avg ?? 5),
    description: String(p.description || ''),
    active: p.active === undefined ? true : Boolean(p.active),
    productGroupId: p.productGroupId
      ? String(p.productGroupId)
      : p.product_group_id
        ? String(p.product_group_id)
        : null,
    saleMode: (p.saleMode ?? p.sale_mode) === 'weight' ? 'weight' : 'unit',
    pricePerKgVnd:
      p.pricePerKgVnd != null ? Number(p.pricePerKgVnd) : p.price_per_kg_vnd != null ? Number(p.price_per_kg_vnd) : null,
    estimatedWeightGrams:
      p.estimatedWeightGrams != null
        ? Number(p.estimatedWeightGrams)
        : p.estimated_weight_grams != null
          ? Number(p.estimated_weight_grams)
          : null,
    storageMode: ((p.storageMode ?? p.storage_mode) as Product['storageMode']) || 'ambient',
    substitutionPolicy:
      ((p.substitutionPolicy ?? p.substitution_policy) as Product['substitutionPolicy']) || 'standard',
  };
}

function normalizeLiveCatalog(raw: Record<string, unknown>): Catalog {
  if (Array.isArray(raw.products) && Array.isArray(raw.categories) && 'delivery' in raw && !('branch' in raw)) {
    return raw as unknown as Catalog;
  }
  const categories = Array.isArray(raw.categories)
    ? raw.categories.map((c: Record<string, unknown>) => ({
        id: String(c.id),
        name: String(c.name || ''),
        subtitle: String(c.subtitle || ''),
        image: String(c.imageUrl || c.image || c.image_url || ''),
      }))
    : [];

  const products: Product[] = Array.isArray(raw.products)
    ? raw.products.map((p: Record<string, unknown>) => mapProductRecord(p))
    : [];

  const zones = Array.isArray(raw.deliveryZones)
    ? raw.deliveryZones.map((z: Record<string, unknown>) => String(z.name || ''))
    : [];
  const branch = (raw.branch || {}) as Record<string, unknown>;
  const cmsRow = (raw.cms || {}) as Record<string, unknown>;
  const cmsContent = (cmsRow.content_json || raw.storefront || undefined) as Catalog['storefront'];

  return {
    branchId: branch.id ? String(branch.id) : undefined,
    categories,
    products,
    promotions: Array.isArray(raw.promotions) ? (raw.promotions as Promotion[]) : [],
    delivery:
      typeof raw.contractVersion === 'number' && raw.delivery && typeof raw.delivery === 'object'
        ? (raw.delivery as NonNullable<Catalog['delivery']>)
        : {
            areas: zones.filter(Boolean),
            supportPhone: String(branch.supportPhone || branch.support_phone || ''),
          },
    storefront: cmsContent,
  };
}

export function normalizeServerOrder(raw: Record<string, unknown>): Order {
  if (Array.isArray(raw.items) && typeof raw.total === 'number' && raw.customer && !('statuses' in raw)) {
    return {
      ...(raw as unknown as Order),
      isDeviceTrial: String(raw.id || '').startsWith('LOCAL-'),
    };
  }
  const statuses = (raw.statuses || {}) as Record<string, string>;
  const amounts = raw.amounts as Order['amounts'] | undefined;
  const recipient = (raw.recipient || raw.customer || {}) as Record<string, string>;
  const rawLines = Array.isArray(raw.lines) ? (raw.lines as Record<string, unknown>[]) : [];

  const mappedLines = rawLines.map((l) => {
    const agreed = (l.agreed || {}) as Record<string, unknown>;
    const fulfilled = (l.fulfilled || {}) as Record<string, unknown>;
    const refund = (l.refund || {}) as Record<string, unknown>;
    return {
      lineId: String(l.lineId || l.id || l.productId),
      productId: String(l.productId || l.product_id),
      name: String(l.name || l.product_name_snapshot || ''),
      image: String(l.imageUrl || l.image || l.image_url_snapshot || ''),
      unit: String(l.unit || l.unit_label_snapshot || ''),
      saleMode: ((l.saleMode || l.sale_mode) === 'weight' ? 'weight' : 'unit') as 'unit' | 'weight',
      substitutionPolicy: (l.substitutionPolicy || l.substitution_policy_snapshot || 'standard') as Product['substitutionPolicy'],
      isMustHave: Boolean(l.isMustHave ?? l.is_must_have),
      agreedQty: Number(agreed.qty ?? l.ordered_qty ?? 1),
      agreedGrams:
        agreed.estimatedGrams != null
          ? Number(agreed.estimatedGrams)
          : l.ordered_grams != null
            ? Number(l.ordered_grams)
            : null,
      agreedUnitPriceVnd: Number(agreed.unitPriceVnd ?? l.agreed_unit_price_vnd ?? agreed.pricePerKgVnd ?? 0),
      agreedPricePerKgVnd:
        agreed.pricePerKgVnd != null
          ? Number(agreed.pricePerKgVnd)
          : l.agreed_price_per_kg_vnd != null
            ? Number(l.agreed_price_per_kg_vnd)
            : null,
      agreedLineTotalVnd: Number(agreed.lineTotalVnd ?? l.agreed_line_total_vnd ?? 0),
      fulfilledQty: Number(fulfilled.qty ?? l.fulfilled_qty ?? agreed.qty ?? 1),
      fulfilledGrams:
        fulfilled.actualGrams != null
          ? Number(fulfilled.actualGrams)
          : l.fulfilled_grams != null
            ? Number(l.fulfilled_grams)
            : null,
      fulfilledLineTotalVnd: Number(fulfilled.lineTotalVnd ?? l.fulfilled_line_total_vnd ?? agreed.lineTotalVnd ?? 0),
      netPaidCapVnd: Number(refund.netPaidCapVnd ?? l.net_customer_paid_line_vnd ?? fulfilled.lineTotalVnd ?? 0),
      refundedQty: Number(refund.refundedQty ?? l.refunded_qty ?? 0),
      refundedAmountVnd: Number(refund.refundedAmountVnd ?? l.refunded_amount_vnd ?? 0),
      resolution: String(fulfilled.resolution ?? l.shortage_resolution ?? 'none'),
    };
  });

  const quoteItems = mappedLines.map((l) => ({
    productId: l.productId,
    name: l.name,
    image: l.image,
    unit: l.unit,
    quantity: l.fulfilledQty || l.agreedQty,
    price: l.agreedUnitPriceVnd || l.agreedLineTotalVnd,
    total: l.fulfilledLineTotalVnd,
    saleMode: l.saleMode,
    pricePerKgVnd: l.agreedPricePerKgVnd,
    estimatedGrams: l.agreedGrams,
    isMustHave: l.isMustHave,
    substitutionPolicy: l.substitutionPolicy,
  }));

  const rawOrderStatus = String(statuses.order || raw.order_status || raw.status || 'pending');
  const rawFulfillment = String(statuses.fulfillment || raw.fulfillment_status || 'unassigned') as Order['fulfillmentStage'];
  const mappedStatus: Order['status'] =
    rawOrderStatus === 'cancel_requested'
      ? 'cancel_requested'
      : rawFulfillment === 'out_for_delivery' && rawOrderStatus !== 'completed' && rawOrderStatus !== 'cancelled'
        ? 'shipping'
        : ['pending', 'confirmed', 'shipping', 'completed', 'cancelled'].includes(rawOrderStatus)
          ? (rawOrderStatus as Order['status'])
          : 'confirmed';

  const subtotal = amounts?.fulfilled.subtotalVnd ?? Number(raw.fulfilled_subtotal_vnd ?? raw.subtotal ?? 0);
  const discount = amounts?.fulfilled.discountVnd ?? Number(raw.final_discount_vnd ?? raw.discount ?? 0);
  const shipping = amounts?.fulfilled.shippingVnd ?? Number(raw.final_shipping_vnd ?? raw.shipping ?? 0);
  const total = amounts?.fulfilled.payableVnd ?? Number(raw.final_payable_vnd ?? raw.total ?? 0);

  return {
    id: String(raw.id),
    version: typeof raw.version === 'number' ? raw.version : 1,
    isDeviceTrial: false,
    items: quoteItems,
    lines: mappedLines,
    subtotal,
    discount,
    shipping,
    total,
    fulfillmentMethod:
      (raw.fulfillmentMethod || raw.fulfillment_method) === 'counter_pickup' ? 'counter_pickup' : 'delivery',
    coupon: String(raw.promoCode || raw.promo_code || raw.coupon || ''),
    fingerprint: String(raw.fingerprint || ''),
    customer: {
      name: String(recipient.name || raw.recipient_name || ''),
      phone: String(recipient.phone || raw.recipient_phone || ''),
      address: String(recipient.address || raw.delivery_address || ''),
      note: String(recipient.note || raw.delivery_note || ''),
    },
    paymentMethod: 'cod',
    status: mappedStatus,
    fulfillmentStage: rawFulfillment,
    createdAt: String(raw.createdAt || raw.created_at || new Date().toISOString()),
    deliveryArea: raw.deliveryArea ? String(raw.deliveryArea) : undefined,
    customerAgreements: raw.customerAgreements as Order['customerAgreements'],
    amounts,
    pendingConfirmations: Array.isArray(raw.pendingConfirmations)
      ? (raw.pendingConfirmations as OrderConfirmationProposal[])
      : [],
    returns: Array.isArray(raw.returns) ? (raw.returns as OrderReturnMilestone[]) : [],
    tickets: Array.isArray(raw.tickets) ? (raw.tickets as SupportTicketSummary[]) : [],
    ownership: raw.ownership as Order['ownership'],
    history: Array.isArray(raw.history) ? (raw.history as Order['history']) : undefined,
  };
}

export async function request<T>(path: string, options: RequestInit = {}): Promise<T> {
  const baseUrl = getApiBaseUrl();
  const normalizedPath = path.startsWith('/api/') ? path : `/api/v1${path.startsWith('/') ? path : `/${path}`}`;
  const headers = new Headers(options.headers || {});
  if (!headers.has('Content-Type') && options.body) {
    headers.set('Content-Type', 'application/json');
  }
  headers.set('X-Contract-Version', '1');
  const token = getSessionToken();
  if (token) {
    headers.set('Authorization', `Bearer ${token}`);
  }

  let response: Response;
  try {
    response = await fetch(`${baseUrl}${normalizedPath}`, {
      ...options,
      headers,
    });
  } catch (err) {
    if (err instanceof DOMException && err.name === 'AbortError') throw err;
    throw new ApiError('Không thể kết nối máy chủ cửa hàng (Supabase API).', 0, 'NETWORK_ERROR');
  }

  const contentType = response.headers.get('content-type') || '';
  let payload: Record<string, unknown> | null = null;
  if (contentType.includes('application/json')) {
    try {
      payload = (await response.json()) as Record<string, unknown>;
    } catch {
      payload = null;
    }
  } else if (response.ok) {
    throw new ApiError('Máy chủ cửa hàng phản hồi định dạng không hợp lệ.', 502, 'INVALID_API_RESPONSE');
  }

  if (response.status === 401) {
    window.dispatchEvent(new Event('vn-session-expired'));
  }

  if (!response.ok) {
    const errObj = (payload?.error && typeof payload.error === 'object' ? payload.error : payload) as Record<string, unknown> | null;
    const message = String(errObj?.message || 'Yêu cầu chưa thành công.');
    const code = String(errObj?.code || '');
    const latestQuote = errObj?.latestQuote as Quote | undefined;
    const details = Array.isArray(errObj?.details) ? (errObj.details as { field: string; message: string }[]) : [];
    throw new ApiError(message, response.status, code, latestQuote, details);
  }

  return (payload ?? ({} as unknown)) as T;
}

export const api = {
  isLiveMode: isLiveStoreMode,

  prepareSession: async () => {
    if (getSessionToken()) return;
    const res = await request<{ sessionToken?: string; token?: string }>('/sessions/bootstrap', {
      method: 'POST',
      body: JSON.stringify({ channel: 'zalo_mini_app' }),
    });
    const token = res.sessionToken || res.token || '';
    if (token) setSessionToken(token);
  },

  newSession: async () => {
    setSessionToken('');
    clearLocal(VERIFIED_ACCOUNT_KEY);
    const res = await request<{ sessionToken?: string; token?: string }>('/sessions/bootstrap', {
      method: 'POST',
      body: JSON.stringify({ channel: 'zalo_mini_app' }),
    });
    const token = res.sessionToken || res.token || '';
    if (token) setSessionToken(token);
  },

  verifyZaloAccount: async (payload: { zaloAccessToken?: string; displayName: string; avatar?: string }) => {
    await api.prepareSession();
    const res = await request<{ customerId: string; name?: string; avatar?: string }>('/auth/zalo-verify', {
      method: 'POST',
      body: JSON.stringify(payload),
    });
    const account: VerifiedAccountState = {
      customerId: res.customerId,
      name: res.name || payload.displayName,
      avatar: res.avatar || payload.avatar,
    };
    saveLocal(VERIFIED_ACCOUNT_KEY, account);
    return account;
  },

  claimGuestOrders: async () => {
    return request<{ claimedCount: number }>('/sessions/claim-guest-orders', {
      method: 'POST',
      headers: { 'Idempotency-Key': requestKey() },
      body: JSON.stringify({}),
    });
  },

  lookupVerifyOrder: async (orderId: string, recipientPhone: string): Promise<Order> => {
    await api.prepareSession();
    const raw = await request<Record<string, unknown>>('/orders/lookup-verify', {
      method: 'POST',
      body: JSON.stringify({
        orderId: orderId.trim().toUpperCase(),
        recipientPhone: recipientPhone.trim(),
      }),
    });
    return normalizeServerOrder((raw.order as Record<string, unknown>) || raw);
  },

  logoutAccount: async () => {
    clearLocal(VERIFIED_ACCOUNT_KEY);
    setSessionToken('');
    await api.prepareSession().catch(() => {});
  },

  catalog: async (branchId?: string): Promise<Catalog> => {
    const qs = branchId ? `?${new URLSearchParams({ branch_id: branchId })}` : '';
    const raw = await request<Record<string, unknown>>(`/catalog${qs}`);
    return normalizeLiveCatalog(raw);
  },

  suggestProducts: async (query: string, branchId?: string, signal?: AbortSignal): Promise<Product[]> => {
    const q = query.trim();
    if (!q) return [];
    const params = new URLSearchParams({ q, limit: '5' });
    if (branchId) params.set('branch_id', branchId);
    const res = await request<{ items?: Record<string, unknown>[] }>(`/products/suggest?${params}`, { signal });
    return Array.isArray(res.items) ? res.items.map(mapProductRecord) : [];
  },

  policies: async (): Promise<PublishedPolicy[]> => {
    const res = await request<{ policies?: Record<string, unknown>[] }>('/policies');
    if (!Array.isArray(res.policies)) return [];
    return res.policies.map((p) => ({
      policyType: String(p.policyType || p.policy_type) as PublishedPolicy['policyType'],
      versionNumber: Number(p.versionNumber ?? p.version_number ?? 1),
      title: String(p.title || ''),
      contentMarkdown: String(p.contentMarkdown || p.content_markdown || ''),
      effectiveFrom: p.effectiveFrom ? String(p.effectiveFrom) : p.effective_from ? String(p.effective_from) : undefined,
    }));
  },

  quote: async (
    cart: CartItem[],
    coupon: string,
    agreements: CheckoutAgreements = DEFAULT_CHECKOUT_AGREEMENTS,
    deliveryArea = ''
  ): Promise<Quote> => {
    await api.prepareSession();
    return request<Quote>('/checkout/quote', {
      method: 'POST',
      body: JSON.stringify({
        items: cart.map((c) => ({
          productId: c.productId,
          qty: c.quantity,
          quantity: c.quantity,
          isMustHave: !!c.isMustHave,
          ...(c.preapprovedSubProductId
            ? {
                preapprovedSubProductId: c.preapprovedSubProductId,
                preapprovedSubMaxPriceVnd: c.preapprovedSubMaxPriceVnd,
              }
            : {}),
        })),
        promoCode: coupon,
        coupon,
        deliveryArea,
        fulfillmentMethod: agreements.fulfillmentMethod,
        redeemPoints: agreements.redeemPoints || 0,
        defaultOosAction: agreements.defaultOosAction,
        allowUnderweightPct: agreements.allowUnderweightPct,
        allowOverweightPct: agreements.allowOverweightPct,
        lineOverageCapVnd: agreements.lineOverageCapVnd,
        orderOverageCapVnd: agreements.orderOverageCapVnd,
      }),
    });
  },

  // Read/delete legacy LOCAL-... trial orders if any remain on the user's device
  deviceTrialOrders: (): Order[] =>
    Object.values(deviceEntries())
      .map((o) => ({ ...o, isDeviceTrial: true }))
      .reverse(),

  deleteDeviceTrialOrder: (id: string) => {
    const all = deviceEntries();
    const next = Object.fromEntries(Object.entries(all).filter(([, o]) => o.id !== id));
    persistDeviceEntries(next);
  },

  clearDeviceTrialOrders: () => {
    clearLocal(DEVICE_ORDERS_KEY);
  },

  orders: async (): Promise<Order[]> => {
    await api.prepareSession();
    const res = await request<{ orders?: Record<string, unknown>[] } | Record<string, unknown>[]>('/orders');
    const list = Array.isArray(res) ? res : Array.isArray(res.orders) ? res.orders : [];
    return list.filter((o) => !String(o.id || '').startsWith('LOCAL-')).map(normalizeServerOrder);
  },

  detail: async (id: string): Promise<Order> => {
    if (id.startsWith('LOCAL-')) {
      const order = Object.values(deviceEntries()).find((o) => o.id === id);
      if (!order) throw new ApiError('Không tìm thấy đơn thử trên thiết bị.', 404);
      return { ...order, isDeviceTrial: true };
    }
    await api.prepareSession();
    const raw = await request<Record<string, unknown>>(`/orders/${encodeURIComponent(id)}`);
    return normalizeServerOrder(raw);
  },

  recover: async (key: string): Promise<{ order: Order | null }> => {
    await api.prepareSession();
    const res = await request<{ status?: string; order?: Record<string, unknown> | null }>(
      `/order-requests/${encodeURIComponent(key)}`
    );
    return { order: res.order ? normalizeServerOrder(res.order) : null };
  },

  order: async (intent: OrderIntent): Promise<Order> => {
    if (intent.mode === 'device_trial' || !intent.contractVersion || intent.key.startsWith('LOCAL-')) {
      throw new ApiError(
        'Yêu cầu đơn thử cũ trên thiết bị không được gửi lên cửa hàng bán thật.',
        400,
        'TRIAL_INTENT_BLOCKED'
      );
    }

    await api.prepareSession();
    const agreements = intent.agreements || DEFAULT_CHECKOUT_AGREEMENTS;
    const raw = await request<Record<string, unknown>>('/orders', {
      method: 'POST',
      headers: { 'Idempotency-Key': intent.key },
      body: JSON.stringify({
        items: intent.items.map((c) => ({
          productId: c.productId,
          qty: c.quantity,
          quantity: c.quantity,
          isMustHave: !!c.isMustHave,
          ...(c.preapprovedSubProductId
            ? {
                preapprovedSubProductId: c.preapprovedSubProductId,
                preapprovedSubMaxPriceVnd: c.preapprovedSubMaxPriceVnd,
              }
            : {}),
        })),
        recipient: intent.customer,
        customer: intent.customer,
        promoCode: intent.coupon,
        coupon: intent.coupon,
        expectedFingerprint: intent.expectedFingerprint,
        quoteFingerprint: intent.expectedFingerprint,
        deliveryArea: intent.deliveryArea,
        fulfillmentMethod: agreements.fulfillmentMethod,
        redeemPoints: agreements.redeemPoints || 0,
        paymentMethod: 'cod',
        defaultOosAction: agreements.defaultOosAction,
        allowUnderweightPct: agreements.allowUnderweightPct,
        allowOverweightPct: agreements.allowOverweightPct,
        lineOverageCapVnd: agreements.lineOverageCapVnd,
        orderOverageCapVnd: agreements.orderOverageCapVnd,
      }),
    });
    return normalizeServerOrder(raw);
  },

  respondConfirmation: async (
    orderId: string,
    confirmationId: string,
    decision: 'accept_substitution' | 'accept_weight' | 'remove_item' | 'reject'
  ): Promise<Order> => {
    const raw = await request<Record<string, unknown>>(
      `/orders/${encodeURIComponent(orderId)}/confirmations/${encodeURIComponent(confirmationId)}/respond`,
      {
        method: 'POST',
        headers: { 'Idempotency-Key': requestKey() },
        body: JSON.stringify({ decision }),
      }
    );
    return normalizeServerOrder(raw);
  },

  cancel: async (id: string, reason: string): Promise<Order> => {
    if (id.startsWith('LOCAL-')) {
      const all = deviceEntries();
      const entry = Object.entries(all).find(([, o]) => o.id === id);
      if (!entry) throw new ApiError('Không tìm thấy đơn.', 404);
      const order: Order = { ...entry[1], isDeviceTrial: true, status: 'cancelled' };
      persistDeviceEntries({ ...all, [entry[0]]: order });
      return order;
    }
    const raw = await request<Record<string, unknown>>(`/orders/${encodeURIComponent(id)}/cancel`, {
      method: 'POST',
      headers: { 'Idempotency-Key': requestKey() },
      body: JSON.stringify({ reason }),
    });
    return normalizeServerOrder(raw);
  },

  rebuyPreview: async (order: Order): Promise<{ lines: RebuyPreviewLine[]; products: Product[] }> => {
    if (!order.id.startsWith('LOCAL-')) {
      await api.prepareSession();
      const [res, catalogData] = await Promise.all([
        request<{ lines?: Record<string, unknown>[] }>(`/orders/${encodeURIComponent(order.id)}/rebuy-preview`, {
          method: 'POST',
          body: JSON.stringify({}),
        }),
        api.catalog(),
      ]);
      if (Array.isArray(res.lines)) {
        const lines: RebuyPreviewLine[] = res.lines.map((l) => {
          const pid = String(l.productId || l.product_id);
          const matched = catalogData.products.find((p) => p.id === pid);
          return {
            productId: pid,
            name: String(l.name || matched?.name || ''),
            image: String(l.image || matched?.image || ''),
            oldUnit: String(l.oldUnit || l.unit || ''),
            currentUnit: String(l.currentUnit || matched?.unit || ''),
            oldPriceVnd: Number(l.oldPriceVnd ?? l.old_price_vnd ?? 0),
            currentPriceVnd: Number(l.currentPriceVnd ?? l.current_price_vnd ?? matched?.price ?? 0),
            requestedQty: Number(l.requestedQty ?? l.quantity ?? 1),
            availableStock: Number(l.availableStock ?? matched?.stock ?? 0),
            active: l.active === undefined ? Boolean(matched && matched.active !== false) : Boolean(l.active),
            product: matched,
          };
        });
        return { lines, products: catalogData.products };
      }
    }

    const fresh = await api.catalog();
    const lines: RebuyPreviewLine[] = order.items.map((line) => {
      const matched = fresh.products.find((p) => p.id === line.productId);
      return {
        productId: line.productId,
        name: matched?.name || line.name,
        image: matched?.image || line.image,
        oldUnit: line.unit,
        currentUnit: matched?.unit || line.unit,
        oldPriceVnd: line.price,
        currentPriceVnd: matched?.price ?? line.price,
        requestedQty: line.quantity,
        availableStock: matched && matched.active !== false ? matched.stock : 0,
        active: Boolean(matched && matched.active !== false),
        product: matched,
      };
    });
    return { lines, products: fresh.products };
  },

  orderSupport: async (orderId: string): Promise<OrderSupportBundle> => {
    if (orderId.startsWith('LOCAL-')) {
      return { tickets: [], returns: [] };
    }
    const res = await request<{ tickets?: SupportTicketSummary[]; returns?: OrderReturnMilestone[] }>(
      `/orders/${encodeURIComponent(orderId)}/support`
    );
    return {
      tickets: Array.isArray(res.tickets) ? res.tickets : [],
      returns: Array.isArray(res.returns) ? res.returns : [],
    };
  },

  createTicket: async (
    orderId: string,
    payload: {
      orderItemId?: string;
      category: SupportTicketSummary['category'];
      subject: string;
      description: string;
    }
  ): Promise<SupportTicketSummary> => {
    return request<SupportTicketSummary>(`/orders/${encodeURIComponent(orderId)}/tickets`, {
      method: 'POST',
      headers: { 'Idempotency-Key': requestKey() },
      body: JSON.stringify(payload),
    });
  },

  createReturn: async (
    orderId: string,
    payload: {
      returnType: 'refund_only' | 'return_and_refund' | 'redelivery_replacement';
      reasonCategory: string;
      customerNote: string;
      evidenceUrls?: string[];
      items: { orderItemId: string; claimedQty: number }[];
    }
  ): Promise<OrderReturnMilestone> => {
    return request<OrderReturnMilestone>(`/orders/${encodeURIComponent(orderId)}/returns`, {
      method: 'POST',
      headers: { 'Idempotency-Key': requestKey() },
      body: JSON.stringify(payload),
    });
  },

  productReviews: async (productId: string): Promise<PublicReview[]> => {
    try {
      const res = await request<{ reviews?: Record<string, unknown>[] }>(
        `/products/${encodeURIComponent(productId)}/reviews`
      );
      if (!Array.isArray(res.reviews)) return [];
      return res.reviews.map((r) => ({
        id: String(r.id),
        productId: String(r.productId || r.product_id || productId),
        displayName: String(r.displayName || r.display_name || r.customer_name || 'Khách hàng'),
        rating: Number(r.rating ?? 5),
        comment: String(r.comment || ''),
        staffReply: r.staffReply ? String(r.staffReply) : r.staff_reply ? String(r.staff_reply) : undefined,
        createdAt: String(r.createdAt || r.created_at || new Date().toISOString()),
      }));
    } catch {
      return [];
    }
  },

  submitReview: async (
    orderId: string,
    payload: { productId: string; rating: number; comment: string }
  ): Promise<PublicReview> => {
    const r = await request<Record<string, unknown>>(`/orders/${encodeURIComponent(orderId)}/reviews`, {
      method: 'POST',
      headers: { 'Idempotency-Key': requestKey() },
      body: JSON.stringify(payload),
    });
    return {
      id: String(r.id || requestKey()),
      productId: payload.productId,
      displayName: String(r.displayName || r.display_name || 'Bạn'),
      rating: Number(r.rating ?? payload.rating),
      comment: String(r.comment ?? payload.comment),
      createdAt: String(r.createdAt || r.created_at || new Date().toISOString()),
    };
  },

  loyaltyProfile: async (): Promise<LoyaltyProfile | null> => {
    if (!readVerifiedAccount()) return null;
    try {
      const raw = await request<Record<string, unknown>>('/loyalty/me');
      if (!raw || raw.enabled === false) return null;
      const tierObj = (raw.tier || { id: 'member', name: 'Thành viên', minSpend: 0, bonusRate: 1 }) as LoyaltyProfile['tier'];
      return {
        enabled: true,
        pointsBalance: Number(raw.pointsBalance ?? raw.points ?? 0),
        lifetimeSpentVnd: Number(raw.lifetimeSpentVnd ?? raw.totalSpent ?? 0),
        pointValueVnd: Number(raw.pointValueVnd ?? raw.pointValue ?? 1000),
        tier: tierObj,
        nextTier: (raw.nextTier as LoyaltyProfile['nextTier']) || null,
        ledger: Array.isArray(raw.ledger)
          ? raw.ledger.map((e: Record<string, unknown>) => ({
              id: (e.id as string | number) || requestKey(),
              entryType: String(e.entryType || e.entry_type || ''),
              pointsDelta: Number(e.pointsDelta ?? e.points_delta ?? 0),
              reason: String(e.reason || ''),
              orderId: e.orderId ? String(e.orderId) : e.order_id ? String(e.order_id) : undefined,
              createdAt: String(e.createdAt || e.created_at || new Date().toISOString()),
            }))
          : [],
      };
    } catch {
      return null;
    }
  },
};

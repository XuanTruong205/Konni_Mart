import type { Catalog, CartItem, Order, Quote, OrderIntent, PublicReview, LoyaltyProfile, OrderSupportData } from '../types';
const base = (import.meta.env.VITE_API_URL || '').replace(/\/$/, '');
export function readLocal<T>(key: string, fallback: T): T {
  try { return JSON.parse(localStorage.getItem(key) || 'null') ?? fallback; } catch { return fallback; }
}
export function saveLocal(key: string, value: unknown) { try { localStorage.setItem(key, JSON.stringify(value)); return true; } catch { return false; } }
export function clearLocal(key: string) { try { localStorage.removeItem(key); } catch { /* Restricted webview. */ } }
export class ApiError extends Error {
  constructor(
    message: string,
    public status = 0,
    public code = '',
    public latestQuote?: Quote,
    public details: { field: string; message: string }[] = [],
    public currentStatus = '',
    public updatedBy = '',
  ) { super(message); }
}
async function send<T>(path: string, options: RequestInit): Promise<T> {
  const controller = new AbortController();
  const timeout = setTimeout(() => controller.abort(new DOMException('Timeout', 'TimeoutError')), 15000);
  const callerSignal = options.signal;
  const onCallerAbort = () => controller.abort(callerSignal?.reason);
  if (callerSignal) {
    if (callerSignal.aborted) controller.abort(callerSignal.reason);
    else callerSignal.addEventListener('abort', onCallerAbort, { once: true });
  }
  try {
    const res = await fetch(`${base}/api${path}`, { ...options, signal: controller.signal });
    const data = await res.json().catch(() => null);
    if (!res.ok) throw new ApiError(data?.error || 'Máy chủ chưa phản hồi. Vui lòng thử lại.', res.status, data?.code, data?.latestQuote, data?.details, data?.currentStatus, data?.updatedBy);
    if (data === null) throw new ApiError('Chưa đọc được kết quả. Vui lòng kiểm tra lại.');
    return data;
  } catch (e) {
    if (e instanceof ApiError) throw e;
    if (callerSignal?.aborted) throw e;
    throw new ApiError('Kết nối bị gián đoạn. Dữ liệu của bạn vẫn được giữ lại.');
  } finally {
    clearTimeout(timeout);
    callerSignal?.removeEventListener('abort', onCallerAbort);
  }
}
let token: string = readLocal('vn-session', '');
let pending: Promise<string> | undefined;
async function session() {
  if (token) return token;
  if (readLocal('vn-pending-order', null)) throw new ApiError('Không tìm thấy khóa phiên của đơn đang kiểm tra. Vui lòng giữ lại mã yêu cầu và liên hệ cửa hàng.', 401);
  pending ??= send<{token:string}>('/sessions', { method: 'POST' }).then(data => {
    token = data.token;
    if (!saveLocal('vn-session', token)) { token = ''; throw new ApiError('Vui lòng cho phép lưu trữ trên thiết bị để giữ quyền truy cập đơn hàng.', 400); }
    return token;
  }).finally(() => { pending = undefined; });
  return pending;
}
export async function request<T>(path: string, options: RequestInit = {}, authenticated = true): Promise<T> {
  const headers = new Headers(options.headers);
  if (options.body) headers.set('Content-Type', 'application/json');
  if (authenticated) headers.set('Authorization', `Bearer ${await session()}`);
  try { return await send<T>(path, { ...options, headers }); }
  catch(e) { if(authenticated && e instanceof ApiError && e.status===401) window.dispatchEvent(new Event('vn-session-expired')); throw e; }
}
export const api = {
  prepareSession: session,
  newSession: async () => { if(readLocal('vn-pending-order',null))throw new ApiError('Cần xác minh đơn đang chờ trước khi đổi phiên.',409);token='';clearLocal('vn-session');return session(); },
  catalog: () => request<Catalog>('/catalog', {}, false),
  quote: (items: CartItem[], coupon: string, customerPhone?: string, redeemPoints?: number) =>
    request<Quote>('/checkout/quote', {
      method: 'POST',
      body: JSON.stringify({
        items,
        coupon,
        ...(customerPhone ? { customerPhone } : {}),
        ...(redeemPoints && redeemPoints > 0 ? { redeemPoints } : {}),
      }),
    }),
  order: (intent: OrderIntent) =>
    request<Order>('/orders', {
      method: 'POST',
      headers: { 'Idempotency-Key': intent.key },
      body: JSON.stringify({
        items: intent.items,
        customer: intent.customer,
        coupon: intent.coupon,
        expectedFingerprint: intent.expectedFingerprint,
        deliveryArea: intent.deliveryArea,
        ...(intent.deliverySlot ? { deliverySlot: intent.deliverySlot } : {}),
        ...(intent.redeemPoints && intent.redeemPoints > 0 ? { redeemPoints: intent.redeemPoints } : {}),
        paymentMethod: 'cod',
      }),
    }),
  recover: (key: string) => request<{order: Order | null}>(`/order-requests/${encodeURIComponent(key)}`),
  detail: (id: string) => request<Order>(`/orders/${encodeURIComponent(id)}`),
  cancel: (id: string, reason: string) => request<Order>(`/orders/${encodeURIComponent(id)}/cancel`, { method: 'POST', body: JSON.stringify({ reason }) }),
  orders: () => request<Order[]>('/orders'),
  orderSupport: (id: string) => request<OrderSupportData>(`/orders/${encodeURIComponent(id)}/support`),
  requestReturn: (id: string, body: { type: 'refund' | 'exchange'; reason: string }) =>
    request<{ id: string; status: string }>(`/orders/${encodeURIComponent(id)}/returns`, { method: 'POST', body: JSON.stringify(body) }),
  createSupportTicket: (id: string, body: { category: 'quality' | 'delivery' | 'missing_item' | 'payment'; subject: string; description: string }) =>
    request<{ id: string; status: string }>(`/orders/${encodeURIComponent(id)}/tickets`, { method: 'POST', body: JSON.stringify(body) }),
  loyalty: (phone = '') => request<LoyaltyProfile>(`/loyalty${phone ? `?phone=${encodeURIComponent(phone)}` : ''}`),
  trackSearch: (query: string, resultCount: number) => {
    const q = query.trim();
    if (q.length < 2) return;
    void fetch(`${base}/api/telemetry/search`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ query: q.slice(0, 80), resultCount: Math.min(1000, Math.max(0, resultCount)) }),
    }).catch(() => {});
  },
  productReviews: (id: string) => request<PublicReview[]>(`/products/${encodeURIComponent(id)}/reviews`, {}, false),
  submitReview: (id: string, body: { customerName: string; rating: number; comment: string }) => request<PublicReview>(`/products/${encodeURIComponent(id)}/reviews`, { method: 'POST', body: JSON.stringify(body) }),
};
export const adminRequest = async <T,>(key: string, path: string, options: RequestInit = {}) => {
  try {
    return await request<T>(`/admin${path}`, { ...options, headers: { Authorization: `Bearer ${key}` } }, false);
  } catch (e) {
    if (e instanceof ApiError && e.status === 401 && path !== '/login' && path !== '/change-password') {
      window.dispatchEvent(new CustomEvent('km-admin-session-expired', { detail: e.message }));
    }
    throw e;
  }
};
export const adminLogin = (email:string,password:string) => request<{token:string;email:string;expiresAt:number}>('/admin/login',{method:'POST',body:JSON.stringify({email:email.trim(),password})},false);
